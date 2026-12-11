create or replace function public.api_budget_commitment_workflow(
  p_action text,
  p_organization_id uuid,
  p_appropriation_id uuid default null,
  p_commitment_id uuid default null,
  p_commitment_type text default 'cabimentacao',
  p_amount numeric default null,
  p_beneficiary_name text default null,
  p_beneficiary_tax_id text default null,
  p_procurement_reference text default null,
  p_description text default null
)
returns jsonb
language plpgsql
security invoker
set search_path = public, budget, core, auth, pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_commitment budget.commitments%rowtype;
  v_appropriation budget.appropriations%rowtype;
  v_number text;
begin
  if v_user is null then
    raise exception 'Autenticação obrigatória.' using errcode = '28000';
  end if;
  if p_organization_id is null then
    raise exception 'Instituição não identificada.' using errcode = '22023';
  end if;
  if not core.has_org_permission(p_organization_id, 'accounting.manage') then
    raise exception 'Sem permissão para gerir cabimentações.' using errcode = '42501';
  end if;

  if p_action = 'create_draft' then
    if p_appropriation_id is null or p_amount is null or p_amount <= 0
       or coalesce(length(trim(p_description)),0) = 0 then
      raise exception 'Indique rubrica, valor positivo e descrição.' using errcode = '22023';
    end if;
    if p_commitment_type not in ('cabimentacao','contract','purchase_order','payroll','other') then
      raise exception 'Tipo de compromisso inválido.' using errcode = '22023';
    end if;

    select * into v_appropriation
    from budget.appropriations
    where id = p_appropriation_id and organization_id = p_organization_id
    for update;
    if not found then
      raise exception 'Rubrica orçamental não encontrada nesta instituição.' using errcode = 'P0002';
    end if;
    if v_appropriation.status not in ('approved','active') then
      raise exception 'A rubrica ainda não está aprovada ou activa.' using errcode = '23514';
    end if;
    if p_amount > (v_appropriation.initial_amount + v_appropriation.revised_amount - v_appropriation.reserved_amount) then
      raise exception 'Saldo disponível insuficiente para a cabimentação.' using errcode = '23514';
    end if;

    v_number := 'CAB-' || to_char(current_date,'YYYY') || '-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,8));
    insert into budget.commitments(
      organization_id, appropriation_id, commitment_number, commitment_type,
      beneficiary_name, beneficiary_tax_id, procurement_reference,
      description, amount, commitment_date, status, created_by
    ) values (
      p_organization_id, p_appropriation_id, v_number, p_commitment_type,
      nullif(trim(p_beneficiary_name),''), nullif(trim(p_beneficiary_tax_id),''),
      nullif(trim(p_procurement_reference),''), trim(p_description),
      p_amount, current_date, 'draft', v_user
    ) returning * into v_commitment;

    insert into budget.workflow_events(
      organization_id, resource_type, resource_id, event_action,
      from_status, to_status, actor_user_id, reason, metadata
    ) values (
      p_organization_id, 'commitment', v_commitment.id, 'created',
      null, 'draft', v_user, 'Registo inicial de cabimentação',
      jsonb_build_object('commitment_number',v_number,'amount',p_amount,'appropriation_id',p_appropriation_id)
    );
    return jsonb_build_object('success',true,'commitment',to_jsonb(v_commitment));
  end if;

  if p_commitment_id is null then
    raise exception 'Identificador do compromisso obrigatório.' using errcode = '22023';
  end if;

  select * into v_commitment
  from budget.commitments
  where id = p_commitment_id and organization_id = p_organization_id
  for update;
  if not found then
    raise exception 'Compromisso não encontrado.' using errcode = 'P0002';
  end if;

  if p_action = 'submit' then
    if v_commitment.status <> 'draft' then
      raise exception 'Apenas registos em rascunho podem ser submetidos.' using errcode = '23514';
    end if;
    update budget.commitments set status = 'submitted'
    where id = v_commitment.id and organization_id = p_organization_id
    returning * into v_commitment;
    insert into budget.workflow_events(organization_id,resource_type,resource_id,event_action,from_status,to_status,actor_user_id,reason,metadata)
    values(p_organization_id,'commitment',v_commitment.id,'submitted','draft','submitted',v_user,'Submetido para aprovação',jsonb_build_object('commitment_number',v_commitment.commitment_number));
    return jsonb_build_object('success',true,'commitment',to_jsonb(v_commitment));
  elsif p_action = 'approve' then
    if not core.has_org_permission(p_organization_id, 'budget.approve') then
      raise exception 'É necessária a permissão de aprovação orçamental.' using errcode = '42501';
    end if;
    if v_commitment.status <> 'submitted' then
      raise exception 'Apenas compromissos submetidos podem ser aprovados.' using errcode = '23514';
    end if;
    if v_commitment.created_by = v_user then
      raise exception 'Separação de funções: o autor do registo não pode aprovar o próprio compromisso.' using errcode = '42501';
    end if;

    select * into v_appropriation
    from budget.appropriations
    where id = v_commitment.appropriation_id and organization_id = p_organization_id
    for update;
    if not found or v_appropriation.status not in ('approved','active') then
      raise exception 'Rubrica orçamental indisponível para aprovação.' using errcode = '23514';
    end if;
    if v_commitment.amount > (v_appropriation.initial_amount + v_appropriation.revised_amount - v_appropriation.reserved_amount) then
      raise exception 'Saldo insuficiente. A rubrica foi actualizada desde o registo.' using errcode = '23514';
    end if;

    update budget.appropriations
      set reserved_amount = reserved_amount + v_commitment.amount,
          committed_amount = committed_amount + v_commitment.amount,
          updated_at = now()
      where id = v_appropriation.id and organization_id = p_organization_id;

    update budget.commitments
      set status = 'reserved', approved_by = v_user, approved_at = now()
      where id = v_commitment.id and organization_id = p_organization_id
      returning * into v_commitment;

    insert into budget.workflow_events(organization_id,resource_type,resource_id,event_action,from_status,to_status,actor_user_id,reason,metadata)
    values(p_organization_id,'commitment',v_commitment.id,'approved','submitted','reserved',v_user,'Cabimentação aprovada e saldo reservado',jsonb_build_object('commitment_number',v_commitment.commitment_number,'amount',v_commitment.amount,'appropriation_id',v_appropriation.id));
    return jsonb_build_object('success',true,'commitment',to_jsonb(v_commitment),'appropriation_id',v_appropriation.id,'reserved_amount_delta',v_commitment.amount);
  else
    raise exception 'Acção não reconhecida.' using errcode = '22023';
  end if;
end;
$$;

revoke all on function public.api_budget_commitment_workflow(text,uuid,uuid,uuid,text,numeric,text,text,text,text) from public, anon;
grant execute on function public.api_budget_commitment_workflow(text,uuid,uuid,uuid,text,numeric,text,text,text,text) to authenticated;
