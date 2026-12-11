-- OT-014: separar permissões orçamentais das permissões contabilísticas.
-- Migração aditiva: mantém dados, tabelas e políticas existentes, alterando apenas os critérios de acesso.

ALTER POLICY budget_adjustments_insert ON budget.appropriation_adjustments
  WITH CHECK (core.has_org_permission(organization_id,'budget.manage') AND requested_by = auth.uid());
ALTER POLICY budget_adjustments_read ON budget.appropriation_adjustments
  USING (core.has_org_permission(organization_id,'budget.read')
      OR core.has_org_permission(organization_id,'budget.manage')
      OR core.has_org_permission(organization_id,'budget.approve')
      OR core.has_org_permission(organization_id,'budget.pay'));
ALTER POLICY budget_adjustments_update ON budget.appropriation_adjustments
  USING (core.has_org_permission(organization_id,'budget.manage')
      OR core.has_org_permission(organization_id,'budget.approve')
      OR core.has_org_permission(organization_id,'budget.pay'))
  WITH CHECK (core.has_org_permission(organization_id,'budget.manage')
      OR core.has_org_permission(organization_id,'budget.approve')
      OR core.has_org_permission(organization_id,'budget.pay'));

ALTER POLICY budget_appropriations_insert ON budget.appropriations
  WITH CHECK (core.has_org_permission(organization_id,'budget.manage') AND created_by = auth.uid());
ALTER POLICY budget_appropriations_read ON budget.appropriations
  USING (core.has_org_permission(organization_id,'budget.read')
      OR core.has_org_permission(organization_id,'budget.manage')
      OR core.has_org_permission(organization_id,'budget.approve')
      OR core.has_org_permission(organization_id,'budget.pay'));
ALTER POLICY budget_appropriations_update ON budget.appropriations
  USING (core.has_org_permission(organization_id,'budget.manage')
      OR core.has_org_permission(organization_id,'budget.approve')
      OR core.has_org_permission(organization_id,'budget.pay'))
  WITH CHECK (core.has_org_permission(organization_id,'budget.manage')
      OR core.has_org_permission(organization_id,'budget.approve')
      OR core.has_org_permission(organization_id,'budget.pay'));

ALTER POLICY budget_commitments_insert ON budget.commitments
  WITH CHECK (core.has_org_permission(organization_id,'budget.manage') AND created_by = auth.uid());
ALTER POLICY budget_commitments_read ON budget.commitments
  USING (core.has_org_permission(organization_id,'budget.read')
      OR core.has_org_permission(organization_id,'budget.manage')
      OR core.has_org_permission(organization_id,'budget.approve')
      OR core.has_org_permission(organization_id,'budget.pay'));
ALTER POLICY budget_commitments_update ON budget.commitments
  USING (core.has_org_permission(organization_id,'budget.manage')
      OR core.has_org_permission(organization_id,'budget.approve')
      OR core.has_org_permission(organization_id,'budget.pay'))
  WITH CHECK (core.has_org_permission(organization_id,'budget.manage')
      OR core.has_org_permission(organization_id,'budget.approve')
      OR core.has_org_permission(organization_id,'budget.pay'));

ALTER POLICY budget_expenditures_insert ON budget.expenditures
  WITH CHECK (core.has_org_permission(organization_id,'budget.manage') AND created_by = auth.uid());
ALTER POLICY budget_expenditures_read ON budget.expenditures
  USING (core.has_org_permission(organization_id,'budget.read')
      OR core.has_org_permission(organization_id,'budget.manage')
      OR core.has_org_permission(organization_id,'budget.approve')
      OR core.has_org_permission(organization_id,'budget.pay'));
ALTER POLICY budget_expenditures_update ON budget.expenditures
  USING (core.has_org_permission(organization_id,'budget.manage')
      OR core.has_org_permission(organization_id,'budget.approve')
      OR core.has_org_permission(organization_id,'budget.pay'))
  WITH CHECK (core.has_org_permission(organization_id,'budget.manage')
      OR core.has_org_permission(organization_id,'budget.approve')
      OR core.has_org_permission(organization_id,'budget.pay'));

ALTER POLICY budget_funding_receipts_insert ON budget.funding_receipts
  WITH CHECK (core.has_org_permission(organization_id,'budget.manage') AND created_by = auth.uid());
ALTER POLICY budget_funding_receipts_read ON budget.funding_receipts
  USING (core.has_org_permission(organization_id,'budget.read')
      OR core.has_org_permission(organization_id,'budget.manage')
      OR core.has_org_permission(organization_id,'budget.approve')
      OR core.has_org_permission(organization_id,'budget.pay'));
ALTER POLICY budget_funding_receipts_update ON budget.funding_receipts
  USING (core.has_org_permission(organization_id,'budget.manage')
      OR core.has_org_permission(organization_id,'budget.approve')
      OR core.has_org_permission(organization_id,'budget.pay'))
  WITH CHECK (core.has_org_permission(organization_id,'budget.manage')
      OR core.has_org_permission(organization_id,'budget.approve')
      OR core.has_org_permission(organization_id,'budget.pay'));

ALTER POLICY budget_funding_sources_insert ON budget.funding_sources
  WITH CHECK (core.has_org_permission(organization_id,'budget.manage') AND created_by = auth.uid());
ALTER POLICY budget_funding_sources_read ON budget.funding_sources
  USING (core.has_org_permission(organization_id,'budget.read')
      OR core.has_org_permission(organization_id,'budget.manage')
      OR core.has_org_permission(organization_id,'budget.approve')
      OR core.has_org_permission(organization_id,'budget.pay'));
ALTER POLICY budget_funding_sources_update ON budget.funding_sources
  USING (core.has_org_permission(organization_id,'budget.manage')
      OR core.has_org_permission(organization_id,'budget.approve')
      OR core.has_org_permission(organization_id,'budget.pay'))
  WITH CHECK (core.has_org_permission(organization_id,'budget.manage')
      OR core.has_org_permission(organization_id,'budget.approve')
      OR core.has_org_permission(organization_id,'budget.pay'));

ALTER POLICY budget_payment_orders_insert ON budget.payment_orders
  WITH CHECK (core.has_org_permission(organization_id,'budget.manage') AND created_by = auth.uid());
ALTER POLICY budget_payment_orders_read ON budget.payment_orders
  USING (core.has_org_permission(organization_id,'budget.read')
      OR core.has_org_permission(organization_id,'budget.manage')
      OR core.has_org_permission(organization_id,'budget.approve')
      OR core.has_org_permission(organization_id,'budget.pay'));
ALTER POLICY budget_payment_orders_update ON budget.payment_orders
  USING (core.has_org_permission(organization_id,'budget.manage')
      OR core.has_org_permission(organization_id,'budget.approve')
      OR core.has_org_permission(organization_id,'budget.pay'))
  WITH CHECK (core.has_org_permission(organization_id,'budget.manage')
      OR core.has_org_permission(organization_id,'budget.approve')
      OR core.has_org_permission(organization_id,'budget.pay'));

ALTER POLICY budget_programs_insert ON budget.programs
  WITH CHECK (core.has_org_permission(organization_id,'budget.manage') AND created_by = auth.uid());
ALTER POLICY budget_programs_read ON budget.programs
  USING (core.has_org_permission(organization_id,'budget.read')
      OR core.has_org_permission(organization_id,'budget.manage')
      OR core.has_org_permission(organization_id,'budget.approve')
      OR core.has_org_permission(organization_id,'budget.pay'));
ALTER POLICY budget_programs_update ON budget.programs
  USING (core.has_org_permission(organization_id,'budget.manage')
      OR core.has_org_permission(organization_id,'budget.approve')
      OR core.has_org_permission(organization_id,'budget.pay'))
  WITH CHECK (core.has_org_permission(organization_id,'budget.manage')
      OR core.has_org_permission(organization_id,'budget.approve')
      OR core.has_org_permission(organization_id,'budget.pay'));
ALTER POLICY budget_workflow_events_insert ON budget.workflow_events
  WITH CHECK ((core.has_org_permission(organization_id,'budget.manage')
      OR core.has_org_permission(organization_id,'budget.approve')
      OR core.has_org_permission(organization_id,'budget.pay')
      OR core.has_org_permission(organization_id,'finance.manage'))
      AND actor_user_id = auth.uid());
ALTER POLICY budget_workflow_events_read ON budget.workflow_events
  USING (core.has_org_permission(organization_id,'budget.read')
      OR core.has_org_permission(organization_id,'budget.manage')
      OR core.has_org_permission(organization_id,'budget.approve')
      OR core.has_org_permission(organization_id,'budget.pay'));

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
  if not core.has_org_permission(p_organization_id, 'budget.manage') then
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


create or replace function public.api_budget_expenditure_workflow(
  p_action text,
  p_organization_id uuid,
  p_expenditure_id uuid default null,
  p_commitment_id uuid default null,
  p_expenditure_type text default 'goods',
  p_document_reference text default null,
  p_supplier_invoice_reference text default null,
  p_description text default null,
  p_gross_amount numeric default null,
  p_expenditure_date date default current_date,
  p_reason text default null
)
returns jsonb
language plpgsql
security invoker
set search_path = public, budget, core, auth, pg_temp
as $function$
declare
  v_user uuid := auth.uid();
  v_commitment budget.commitments%rowtype;
  v_expenditure budget.expenditures%rowtype;
  v_appropriation budget.appropriations%rowtype;
  v_number text;
  v_pending numeric := 0;
  v_liquidated numeric := 0;
begin
  if v_user is null then raise exception 'Autenticação obrigatória.' using errcode = '28000'; end if;
  if p_organization_id is null then raise exception 'Instituição não identificada.' using errcode = '22023'; end if;
  if not core.has_org_permission(p_organization_id, 'budget.manage') then
    raise exception 'Sem permissão para gerir despesas.' using errcode = '42501';
  end if;

  if p_action = 'create_draft' then
    if p_commitment_id is null or p_gross_amount is null or p_gross_amount <= 0
       or coalesce(length(trim(p_description)),0) = 0
       or coalesce(length(trim(p_document_reference)),0) = 0 or p_expenditure_date is null then
      raise exception 'Indique compromisso, valor positivo, descrição, documento de suporte e data.' using errcode = '22023';
    end if;
    if p_expenditure_type not in ('goods','services','payroll','utilities','maintenance','capital','other') then
      raise exception 'Tipo de despesa inválido.' using errcode = '22023';
    end if;
    select * into v_commitment from budget.commitments
    where id=p_commitment_id and organization_id=p_organization_id for update;
    if not found or v_commitment.status not in ('reserved','partially_liquidated') then
      raise exception 'A despesa exige uma cabimentação aprovada e com saldo.' using errcode = '23514';
    end if;
    select coalesce(sum(gross_amount),0) into v_pending from budget.expenditures
    where organization_id=p_organization_id and commitment_id=v_commitment.id
      and status not in ('rejected','cancelled');
    if v_pending + p_gross_amount > v_commitment.amount then
      raise exception 'O valor ultrapassa o saldo ainda não utilizado do compromisso.' using errcode = '23514';
    end if;
    v_number := 'DES-' || to_char(current_date,'YYYY') || '-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,8));
    insert into budget.expenditures(organization_id,commitment_id,expenditure_number,expenditure_type,document_reference,supplier_invoice_reference,description,gross_amount,expenditure_date,status,created_by)
    values(p_organization_id,v_commitment.id,v_number,p_expenditure_type,nullif(trim(p_document_reference),''),nullif(trim(p_supplier_invoice_reference),''),trim(p_description),p_gross_amount,p_expenditure_date,'draft',v_user)
    returning * into v_expenditure;
    insert into budget.workflow_events(organization_id,resource_type,resource_id,event_action,from_status,to_status,actor_user_id,reason,metadata)
    values(p_organization_id,'expenditure',v_expenditure.id,'created',null,'draft',v_user,'Registo inicial de despesa',jsonb_build_object('expenditure_number',v_number,'commitment_id',v_commitment.id,'gross_amount',p_gross_amount));
    return jsonb_build_object('success',true,'expenditure',to_jsonb(v_expenditure));
  end if;

  if p_expenditure_id is null then raise exception 'Identificador da despesa obrigatório.' using errcode = '22023'; end if;
  select * into v_expenditure from budget.expenditures
  where id=p_expenditure_id and organization_id=p_organization_id for update;
  if not found then raise exception 'Despesa não encontrada nesta instituição.' using errcode = 'P0002'; end if;
  select * into v_commitment from budget.commitments
  where id=v_expenditure.commitment_id and organization_id=p_organization_id for update;
  if not found then raise exception 'Compromisso associado não encontrado.' using errcode = 'P0002'; end if;

  if p_action = 'submit' then
    if v_expenditure.status <> 'draft' then raise exception 'Apenas despesas em rascunho podem ser submetidas.' using errcode = '23514'; end if;
    update budget.expenditures set status='submitted' where id=v_expenditure.id and organization_id=p_organization_id returning * into v_expenditure;
    insert into budget.workflow_events(organization_id,resource_type,resource_id,event_action,from_status,to_status,actor_user_id,reason,metadata)
    values(p_organization_id,'expenditure',v_expenditure.id,'submitted','draft','submitted',v_user,'Submetida para conferência documental',jsonb_build_object('expenditure_number',v_expenditure.expenditure_number));
    return jsonb_build_object('success',true,'expenditure',to_jsonb(v_expenditure));
  elsif p_action = 'verify' then
    if not core.has_org_permission(p_organization_id,'budget.approve') then raise exception 'É necessária a permissão de aprovação orçamental para validar a despesa.' using errcode = '42501'; end if;
    if v_expenditure.status <> 'submitted' then raise exception 'Apenas despesas submetidas podem ser validadas.' using errcode = '23514'; end if;
    if v_expenditure.created_by = v_user then raise exception 'Separação de funções: o autor não pode validar a própria despesa.' using errcode = '42501'; end if;
    if coalesce(length(trim(v_expenditure.document_reference)),0)=0 then raise exception 'Documento de suporte obrigatório para validação.' using errcode = '23514'; end if;
    update budget.expenditures set status='verified',verified_by=v_user,verified_at=now()
    where id=v_expenditure.id and organization_id=p_organization_id returning * into v_expenditure;
    insert into budget.workflow_events(organization_id,resource_type,resource_id,event_action,from_status,to_status,actor_user_id,reason,metadata)
    values(p_organization_id,'expenditure',v_expenditure.id,'verified','submitted','verified',v_user,'Documentação conferida',jsonb_build_object('document_reference',v_expenditure.document_reference,'supplier_invoice_reference',v_expenditure.supplier_invoice_reference,'gross_amount',v_expenditure.gross_amount));
    return jsonb_build_object('success',true,'expenditure',to_jsonb(v_expenditure));
  elsif p_action = 'liquidate' then
    if not core.has_org_permission(p_organization_id,'budget.approve') then raise exception 'É necessária a permissão de aprovação orçamental para liquidar a despesa.' using errcode = '42501'; end if;
    if v_expenditure.status <> 'verified' then raise exception 'Apenas despesas validadas podem ser liquidadas.' using errcode = '23514'; end if;
    if v_expenditure.created_by=v_user or v_expenditure.verified_by=v_user then raise exception 'Separação de funções: o autor ou validador não pode liquidar a mesma despesa.' using errcode = '42501'; end if;
    select * into v_appropriation from budget.appropriations
    where id=v_commitment.appropriation_id and organization_id=p_organization_id for update;
    if not found then raise exception 'Rubrica orçamental não encontrada.' using errcode = 'P0002'; end if;
    select coalesce(sum(gross_amount),0) into v_liquidated from budget.expenditures
    where organization_id=p_organization_id and commitment_id=v_commitment.id and status in ('liquidated','paid');
    if v_liquidated+v_expenditure.gross_amount>v_commitment.amount then raise exception 'A liquidação ultrapassa o valor cabimentado disponível.' using errcode = '23514'; end if;
    if v_appropriation.liquidated_amount+v_expenditure.gross_amount>v_appropriation.committed_amount then raise exception 'A liquidação ultrapassa o compromisso total da rubrica.' using errcode = '23514'; end if;
    update budget.expenditures set status='liquidated',liquidated_by=v_user,liquidated_at=now()
    where id=v_expenditure.id and organization_id=p_organization_id returning * into v_expenditure;
    update budget.appropriations set liquidated_amount=liquidated_amount+v_expenditure.gross_amount,updated_at=now()
    where id=v_appropriation.id and organization_id=p_organization_id;
    select coalesce(sum(gross_amount),0) into v_liquidated from budget.expenditures
    where organization_id=p_organization_id and commitment_id=v_commitment.id and status in ('liquidated','paid');
    update budget.commitments set status=case when v_liquidated>=amount then 'liquidated' else 'partially_liquidated' end
    where id=v_commitment.id and organization_id=p_organization_id returning * into v_commitment;
    insert into budget.workflow_events(organization_id,resource_type,resource_id,event_action,from_status,to_status,actor_user_id,reason,metadata)
    values(p_organization_id,'expenditure',v_expenditure.id,'liquidated','verified','liquidated',v_user,'Despesa liquidada; pagamento permanece por executar',jsonb_build_object('gross_amount',v_expenditure.gross_amount,'commitment_id',v_commitment.id,'commitment_liquidated_total',v_liquidated));
    return jsonb_build_object('success',true,'expenditure',to_jsonb(v_expenditure),'commitment',to_jsonb(v_commitment),'appropriation_id',v_appropriation.id,'payment_executed',false);
  elsif p_action = 'reject' then
    if not core.has_org_permission(p_organization_id,'budget.approve') then raise exception 'É necessária a permissão de aprovação orçamental para rejeitar a despesa.' using errcode = '42501'; end if;
    if v_expenditure.status not in ('submitted','verified') or coalesce(length(trim(p_reason)),0)=0 then raise exception 'Só é possível rejeitar despesas submetidas ou validadas, indicando o motivo.' using errcode = '23514'; end if;
    if v_expenditure.created_by=v_user then raise exception 'O autor do registo não pode rejeitar a própria despesa.' using errcode = '42501'; end if;
    update budget.expenditures set status='rejected' where id=v_expenditure.id and organization_id=p_organization_id returning * into v_expenditure;
    insert into budget.workflow_events(organization_id,resource_type,resource_id,event_action,from_status,to_status,actor_user_id,reason,metadata)
    values(p_organization_id,'expenditure',v_expenditure.id,'rejected',case when v_expenditure.verified_at is null then 'submitted' else 'verified' end,'rejected',v_user,trim(p_reason),jsonb_build_object('expenditure_number',v_expenditure.expenditure_number,'gross_amount',v_expenditure.gross_amount));
    return jsonb_build_object('success',true,'expenditure',to_jsonb(v_expenditure));
  else
    raise exception 'Acção não reconhecida.' using errcode = '22023';
  end if;
end;
$function$;
revoke all on function public.api_budget_expenditure_workflow(text,uuid,uuid,uuid,text,text,text,text,numeric,date,text) from public, anon;
grant execute on function public.api_budget_expenditure_workflow(text,uuid,uuid,uuid,text,text,text,text,numeric,date,text) to authenticated;


-- OT-011: ordens de pagamento com segregação de funções e confirmação documental.
CREATE OR REPLACE FUNCTION public.api_budget_payment_order_workflow(p_action text, p_organization_id uuid, p_payment_order_id uuid DEFAULT NULL::uuid, p_expenditure_id uuid DEFAULT NULL::uuid, p_amount numeric DEFAULT NULL::numeric, p_payment_method text DEFAULT 'bank_transfer'::text, p_beneficiary_name text DEFAULT NULL::text, p_beneficiary_account text DEFAULT NULL::text, p_bank_name text DEFAULT NULL::text, p_due_date date DEFAULT NULL::date, p_payment_reference text DEFAULT NULL::text, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'budget', 'core', 'auth', 'pg_temp'
AS $function$
declare
 v_user uuid:=auth.uid();
 v_order budget.payment_orders%rowtype;
 v_exp budget.expenditures%rowtype;
 v_commitment budget.commitments%rowtype;
 v_appropriation budget.appropriations%rowtype;
 v_number text;
 v_reserved numeric:=0;
 v_paid numeric:=0;
begin
 if v_user is null then raise exception 'Autenticação obrigatória.' using errcode='28000'; end if;
 if p_organization_id is null then raise exception 'Instituição não identificada.' using errcode='22023'; end if;
 if not core.has_org_permission(p_organization_id,'accounting.manage') then
  raise exception 'Sem permissão para gerir ordens de pagamento.' using errcode='42501';
 end if;

 if p_action='create_draft' then
  if p_expenditure_id is null or p_amount is null or p_amount<=0
   or coalesce(length(trim(p_beneficiary_name)),0)=0
   or p_payment_method not in ('bank_transfer','treasury_transfer','cheque','cash','other') then
   raise exception 'Indique despesa liquidada, valor positivo, beneficiário e método de pagamento válido.' using errcode='22023';
  end if;
  select * into v_exp from budget.expenditures
   where id=p_expenditure_id and organization_id=p_organization_id for update;
  if not found or v_exp.status not in ('liquidated','paid') then
   raise exception 'A ordem exige uma despesa liquidada.' using errcode='23514';
  end if;
  select coalesce(sum(amount),0) into v_reserved from budget.payment_orders
   where organization_id=p_organization_id and expenditure_id=v_exp.id
    and status not in ('rejected','cancelled');
  if v_reserved+p_amount>v_exp.gross_amount then
   raise exception 'O total das ordens ultrapassa o valor da despesa.' using errcode='23514';
  end if;
  v_number:='OP-'||to_char(current_date,'YYYY')||'-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,8));
  insert into budget.payment_orders(organization_id,expenditure_id,payment_order_number,amount,payment_method,beneficiary_name,beneficiary_account,bank_name,due_date,status,created_by)
  values(p_organization_id,v_exp.id,v_number,p_amount,p_payment_method,trim(p_beneficiary_name),nullif(trim(p_beneficiary_account),''),nullif(trim(p_bank_name),''),p_due_date,'draft',v_user)
  returning * into v_order;
  insert into budget.workflow_events(organization_id,resource_type,resource_id,event_action,from_status,to_status,actor_user_id,reason,metadata)
  values(p_organization_id,'payment_order',v_order.id,'created',null,'draft',v_user,'Ordem de pagamento criada',jsonb_build_object('payment_order_number',v_number,'expenditure_id',v_exp.id,'amount',p_amount,'payment_method',p_payment_method));
  return jsonb_build_object('success',true,'payment_order',to_jsonb(v_order),'payment_executed',false);
 end if;

 if p_payment_order_id is null then raise exception 'Identificador da ordem de pagamento obrigatório.' using errcode='22023'; end if;
 select * into v_order from budget.payment_orders
  where id=p_payment_order_id and organization_id=p_organization_id for update;
 if not found then raise exception 'Ordem de pagamento não encontrada.' using errcode='P0002'; end if;
 select * into v_exp from budget.expenditures
  where id=v_order.expenditure_id and organization_id=p_organization_id for update;
 if not found then raise exception 'Despesa associada não encontrada.' using errcode='P0002'; end if;

 if p_action='submit' then
  if v_order.status<>'draft' then raise exception 'Apenas ordens em rascunho podem ser submetidas.' using errcode='23514'; end if;
  update budget.payment_orders set status='submitted' where id=v_order.id and organization_id=p_organization_id returning * into v_order;
  insert into budget.workflow_events(organization_id,resource_type,resource_id,event_action,from_status,to_status,actor_user_id,reason,metadata)
  values(p_organization_id,'payment_order',v_order.id,'submitted','draft','submitted',v_user,'Ordem submetida para autorização',jsonb_build_object('amount',v_order.amount));
  return jsonb_build_object('success',true,'payment_order',to_jsonb(v_order));
 elsif p_action='authorize' then
  if not core.has_org_permission(p_organization_id,'budget.approve') then raise exception 'É necessária a permissão de aprovação orçamental.' using errcode='42501'; end if;
  if v_order.status<>'submitted' then raise exception 'Apenas ordens submetidas podem ser autorizadas.' using errcode='23514'; end if;
  if v_order.created_by=v_user then raise exception 'Separação de funções: o criador não pode autorizar a própria ordem.' using errcode='42501'; end if;
  update budget.payment_orders set status='authorized',authorized_by=v_user,authorized_at=now()
   where id=v_order.id and organization_id=p_organization_id returning * into v_order;
  insert into budget.workflow_events(organization_id,resource_type,resource_id,event_action,from_status,to_status,actor_user_id,reason,metadata)
  values(p_organization_id,'payment_order',v_order.id,'authorized','submitted','authorized',v_user,'Ordem autorizada; aguarda confirmação de execução',jsonb_build_object('amount',v_order.amount,'beneficiary_name',v_order.beneficiary_name));
  return jsonb_build_object('success',true,'payment_order',to_jsonb(v_order),'payment_executed',false);
 elsif p_action='mark_paid' then
  if not core.has_org_permission(p_organization_id,'budget.pay') then raise exception 'É necessária a permissão de registo de pagamentos.' using errcode='42501'; end if;
  if v_order.status<>'authorized' then raise exception 'Apenas ordens autorizadas podem ser registadas como pagas.' using errcode='23514'; end if;
  if v_order.created_by=v_user or v_order.authorized_by=v_user then raise exception 'Separação de funções: criador ou autorizador não pode confirmar o pagamento.' using errcode='42501'; end if;
  if coalesce(length(trim(p_payment_reference)),0)=0 then raise exception 'A referência do comprovativo bancário ou de tesouraria é obrigatória.' using errcode='22023'; end if;
  select coalesce(sum(amount),0) into v_paid from budget.payment_orders
   where organization_id=p_organization_id and expenditure_id=v_exp.id and status='paid';
  if v_paid+v_order.amount>v_exp.gross_amount then raise exception 'O pagamento ultrapassa o valor liquidado.' using errcode='23514'; end if;
  select * into v_commitment from budget.commitments
   where id=v_exp.commitment_id and organization_id=p_organization_id for update;
  if not found then raise exception 'Compromisso associado não encontrado.' using errcode='P0002'; end if;
  select * into v_appropriation from budget.appropriations
   where id=v_commitment.appropriation_id and organization_id=p_organization_id for update;
  if not found then raise exception 'Rubrica orçamental não encontrada.' using errcode='P0002'; end if;
  update budget.payment_orders set status='paid',payment_reference=trim(p_payment_reference),paid_at=now(),paid_by=v_user
   where id=v_order.id and organization_id=p_organization_id returning * into v_order;
  update budget.appropriations set paid_amount=paid_amount+v_order.amount,updated_at=now()
   where id=v_appropriation.id and organization_id=p_organization_id;
  select coalesce(sum(amount),0) into v_paid from budget.payment_orders
   where organization_id=p_organization_id and expenditure_id=v_exp.id and status='paid';
  if v_paid>=v_exp.gross_amount then
   update budget.expenditures set status='paid' where id=v_exp.id and organization_id=p_organization_id;
  end if;
  insert into budget.workflow_events(organization_id,resource_type,resource_id,event_action,from_status,to_status,actor_user_id,reason,metadata)
  values(p_organization_id,'payment_order',v_order.id,'payment_recorded','authorized','paid',v_user,'Pagamento registado com referência de comprovativo; transferência não executada pelo ERP',jsonb_build_object('amount',v_order.amount,'payment_reference',v_order.payment_reference,'expenditure_id',v_exp.id,'expenditure_paid_total',v_paid,'payment_executed_by_erp',false));
  return jsonb_build_object('success',true,'payment_order',to_jsonb(v_order),'appropriation_id',v_appropriation.id,'expenditure_paid_total',v_paid,'payment_executed_by_erp',false);
 elsif p_action='reject' then
  if not core.has_org_permission(p_organization_id,'budget.approve') then raise exception 'É necessária a permissão de aprovação orçamental.' using errcode='42501'; end if;
  if v_order.status<>'submitted' or coalesce(length(trim(p_reason)),0)=0 then raise exception 'Só é possível rejeitar ordens submetidas, indicando o motivo.' using errcode='23514'; end if;
  if v_order.created_by=v_user then raise exception 'O criador não pode rejeitar a própria ordem.' using errcode='42501'; end if;
  update budget.payment_orders set status='rejected' where id=v_order.id and organization_id=p_organization_id returning * into v_order;
  insert into budget.workflow_events(organization_id,resource_type,resource_id,event_action,from_status,to_status,actor_user_id,reason,metadata)
  values(p_organization_id,'payment_order',v_order.id,'rejected','submitted','rejected',v_user,trim(p_reason),jsonb_build_object('amount',v_order.amount));
  return jsonb_build_object('success',true,'payment_order',to_jsonb(v_order));
 else
  raise exception 'Acção não reconhecida.' using errcode='22023';
 end if;
end;
$function$

revoke all on function public.api_budget_payment_order_workflow(text,uuid,uuid,uuid,numeric,text,text,text,text,date,text,text) from public, anon;
grant execute on function public.api_budget_payment_order_workflow(text,uuid,uuid,uuid,numeric,text,text,text,text,date,text,text) to authenticated;
CREATE OR REPLACE FUNCTION public.api_budget_execution_workspace(p_organization_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'budget', 'core', 'pg_temp'
AS $function$
declare
  v_result jsonb;
begin
  if auth.uid() is null then
    raise exception 'Autenticação obrigatória.' using errcode = '28000';
  end if;

  if not core.has_org_permission(p_organization_id, 'budget.read') then
    raise exception 'Sem permissão para consultar o orçamento.' using errcode = '42501';
  end if;

  select jsonb_build_object(
    'permissions', jsonb_build_object(
      'can_manage', core.has_org_permission(p_organization_id, 'budget.manage'),
      'can_approve', core.has_org_permission(p_organization_id, 'budget.approve'),
      'can_pay', core.has_org_permission(p_organization_id, 'budget.pay')
    ),
    'appropriations', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.fiscal_year desc, x.program_code asc, x.appropriation_code asc)
      from budget.v_appropriation_execution x
      where x.organization_id = p_organization_id
    ), '[]'::jsonb),
    'funding_sources', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.source_code asc)
      from budget.v_funding_receipts_summary x
      where x.organization_id = p_organization_id
    ), '[]'::jsonb),
    'programs', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.id, 'fiscal_year', p.fiscal_year, 'program_code', p.program_code,
        'program_name', p.program_name, 'functional_classification', p.functional_classification,
        'economic_classification', p.economic_classification, 'cost_center_code', p.cost_center_code,
        'facility_id', p.facility_id, 'status', p.status, 'created_at', p.created_at
      ) order by p.fiscal_year desc, p.program_code asc)
      from budget.programs p where p.organization_id = p_organization_id
    ), '[]'::jsonb),
    'commitments', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', c.id, 'appropriation_id', c.appropriation_id, 'commitment_number', c.commitment_number,
        'commitment_type', c.commitment_type, 'beneficiary_name', c.beneficiary_name, 'created_by', c.created_by,
        'procurement_reference', c.procurement_reference, 'description', c.description,
        'amount', c.amount, 'commitment_date', c.commitment_date, 'status', c.status,
        'approved_at', c.approved_at, 'created_at', c.created_at
      ) order by c.commitment_date desc, c.created_at desc)
      from (
        select * from budget.commitments
        where organization_id = p_organization_id
        order by commitment_date desc, created_at desc limit 100
      ) c
    ), '[]'::jsonb),
    'expenditures', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', e.id, 'commitment_id', e.commitment_id, 'expenditure_number', e.expenditure_number,
        'expenditure_type', e.expenditure_type, 'document_reference', e.document_reference,
        'supplier_invoice_reference', e.supplier_invoice_reference, 'description', e.description,
        'gross_amount', e.gross_amount, 'expenditure_date', e.expenditure_date, 'status', e.status,
        'verified_at', e.verified_at, 'liquidated_at', e.liquidated_at, 'created_at', e.created_at
      ) order by e.expenditure_date desc, e.created_at desc)
      from (
        select * from budget.expenditures
        where organization_id = p_organization_id
        order by expenditure_date desc, created_at desc limit 100
      ) e
    ), '[]'::jsonb),
    'payment_orders', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', po.id, 'expenditure_id', po.expenditure_id, 'payment_order_number', po.payment_order_number,
        'amount', po.amount, 'payment_method', po.payment_method, 'beneficiary_name', po.beneficiary_name,
        'bank_name', po.bank_name, 'due_date', po.due_date, 'status', po.status,
        'payment_reference', po.payment_reference, 'paid_at', po.paid_at,
        'authorized_at', po.authorized_at, 'created_at', po.created_at
      ) order by po.created_at desc)
      from (
        select * from budget.payment_orders
        where organization_id = p_organization_id
        order by created_at desc limit 100
      ) po
    ), '[]'::jsonb),
    'adjustments', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', a.id, 'appropriation_id', a.appropriation_id, 'adjustment_number', a.adjustment_number,
        'adjustment_type', a.adjustment_type, 'amount', a.amount, 'justification', a.justification,
        'legal_reference', a.legal_reference, 'status', a.status,
        'requested_at', a.requested_at, 'decided_at', a.decided_at, 'decision_note', a.decision_note
      ) order by a.requested_at desc)
      from (
        select * from budget.appropriation_adjustments
        where organization_id = p_organization_id
        order by requested_at desc limit 100
      ) a
    ), '[]'::jsonb),
    'funding_receipts', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', fr.id, 'funding_source_id', fr.funding_source_id, 'receipt_number', fr.receipt_number,
        'receipt_date', fr.receipt_date, 'amount', fr.amount, 'currency_code', fr.currency_code,
        'treasury_reference', fr.treasury_reference, 'description', fr.description,
        'status', fr.status, 'confirmed_at', fr.confirmed_at, 'created_at', fr.created_at
      ) order by fr.receipt_date desc, fr.created_at desc)
      from (
        select * from budget.funding_receipts
        where organization_id = p_organization_id
        order by receipt_date desc, created_at desc limit 100
      ) fr
    ), '[]'::jsonb),
    'workflow_events', coalesce((
      select jsonb_agg(to_jsonb(w) order by w.occurred_at desc)
      from (
        select resource_type, resource_id, event_action, from_status, to_status,
               actor_user_id, reason, metadata, occurred_at
        from budget.workflow_events
        where organization_id = p_organization_id
        order by occurred_at desc limit 100
      ) w
    ), '[]'::jsonb),
    'totals', (
      select jsonb_build_object(
        'programs', (select count(*) from budget.programs where organization_id = p_organization_id),
        'appropriations', count(*),
        'initial_amount', coalesce(sum(initial_amount), 0),
        'revised_amount', coalesce(sum(initial_amount + revised_amount), 0),
        'reserved_amount', coalesce(sum(reserved_amount), 0),
        'committed_amount', coalesce(sum(committed_amount), 0),
        'liquidated_amount', coalesce(sum(liquidated_amount), 0),
        'paid_amount', coalesce(sum(paid_amount), 0),
        'available_to_reserve', coalesce(sum(greatest(initial_amount + revised_amount - reserved_amount, 0)), 0),
        'uncommitted_amount', coalesce(sum(greatest(initial_amount + revised_amount - committed_amount, 0)), 0),
        'commitments_count', (select count(*) from budget.commitments where organization_id = p_organization_id),
        'expenditures_count', (select count(*) from budget.expenditures where organization_id = p_organization_id),
        'payment_orders_count', (select count(*) from budget.payment_orders where organization_id = p_organization_id),
        'pending_adjustments_count', (select count(*) from budget.appropriation_adjustments where organization_id = p_organization_id and status = 'submitted'),
        'confirmed_receipts_amount', (select coalesce(sum(amount), 0) from budget.funding_receipts where organization_id = p_organization_id and status = 'confirmed')
      )
      from budget.appropriations
      where organization_id = p_organization_id
    )
  ) into v_result;

  return v_result;
end;
$function$

