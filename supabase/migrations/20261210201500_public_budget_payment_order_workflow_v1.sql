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