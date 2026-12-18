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
  if not core.has_org_permission(p_organization_id, 'accounting.manage') then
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
