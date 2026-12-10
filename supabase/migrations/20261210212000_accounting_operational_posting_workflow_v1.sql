-- OT-013: mapas contabilísticos de integração das despesas e pagamentos.
create table if not exists accounting.operational_posting_mappings (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null references core.organizations(id) on delete cascade,
 event_type text not null check(event_type in ('expenditure_liquidation','payment_settlement')),
 debit_account_id uuid not null, credit_account_id uuid not null, journal_id uuid not null,
 active boolean not null default true, created_by uuid not null default auth.uid() references auth.users(id),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 constraint operational_mapping_event_unique unique(organization_id,event_type),
 constraint operational_mapping_debit_fk foreign key(organization_id,debit_account_id) references accounting.accounts(organization_id,id) on delete restrict,
 constraint operational_mapping_credit_fk foreign key(organization_id,credit_account_id) references accounting.accounts(organization_id,id) on delete restrict,
 constraint operational_mapping_accounts_different check(debit_account_id<>credit_account_id)
);
alter table accounting.operational_posting_mappings enable row level security;
alter table accounting.operational_posting_mappings force row level security;
create policy operational_mapping_read on accounting.operational_posting_mappings for select to authenticated using(core.has_org_permission(organization_id,'accounting.manage') or core.has_org_permission(organization_id,'accounting.post'));
create policy operational_mapping_insert on accounting.operational_posting_mappings for insert to authenticated with check(core.has_org_permission(organization_id,'accounting.manage') and created_by=auth.uid());
create policy operational_mapping_update on accounting.operational_posting_mappings for update to authenticated using(core.has_org_permission(organization_id,'accounting.manage')) with check(core.has_org_permission(organization_id,'accounting.manage'));
grant select,insert,update on accounting.operational_posting_mappings to authenticated;
revoke all on accounting.operational_posting_mappings from anon;
CREATE OR REPLACE FUNCTION public.api_accounting_operational_posting_workflow(p_action text, p_organization_id uuid, p_event_type text DEFAULT NULL::text, p_debit_account_id uuid DEFAULT NULL::uuid, p_credit_account_id uuid DEFAULT NULL::uuid, p_journal_id uuid DEFAULT NULL::uuid, p_source_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'accounting', 'budget', 'core', 'auth', 'pg_temp'
AS $function$
declare v_user uuid:=auth.uid();v_map accounting.operational_posting_mappings%rowtype;
 v_entry_id uuid;v_entry_status text;v_date date;v_amount numeric;v_description text;
 v_source_type text;v_period uuid;v_journal uuid;v_debit uuid;v_credit uuid;v_result jsonb;
begin
 if v_user is null then raise exception 'Autenticação obrigatória.' using errcode='28000';end if;
 if p_organization_id is null or not core.has_org_permission(p_organization_id,'accounting.manage') then raise exception 'Permissão accounting.manage obrigatória.' using errcode='42501';end if;
 if p_action='save_mapping' then
  if not core.has_org_permission(p_organization_id,'accounting.post') then raise exception 'Permissão accounting.post obrigatória para configurar mapas contabilísticos.' using errcode='42501';end if;
  if p_event_type not in ('expenditure_liquidation','payment_settlement') or p_debit_account_id is null or p_credit_account_id is null or p_journal_id is null or p_debit_account_id=p_credit_account_id then raise exception 'Mapa contabilístico incompleto.' using errcode='22023';end if;
  if not exists(select 1 from accounting.accounts where organization_id=p_organization_id and id=p_debit_account_id and active and is_postable)
   or not exists(select 1 from accounting.accounts where organization_id=p_organization_id and id=p_credit_account_id and active and is_postable)
   or not exists(select 1 from accounting.journals where organization_id=p_organization_id and id=p_journal_id and active) then raise exception 'As contas e o diário devem estar activos e ser válidos para esta instituição.' using errcode='23514';end if;
  insert into accounting.operational_posting_mappings(organization_id,event_type,debit_account_id,credit_account_id,journal_id,active,created_by,updated_at)
  values(p_organization_id,p_event_type,p_debit_account_id,p_credit_account_id,p_journal_id,true,v_user,now())
  on conflict(organization_id,event_type) do update set debit_account_id=excluded.debit_account_id,credit_account_id=excluded.credit_account_id,journal_id=excluded.journal_id,active=true,updated_at=now()
  returning * into v_map;
  return jsonb_build_object('success',true,'mapping',to_jsonb(v_map));
 elsif p_action='generate_draft' then
  if not core.has_org_permission(p_organization_id,'accounting.post') then raise exception 'Permissão accounting.post obrigatória para gerar lançamentos.' using errcode='42501';end if;
  if p_source_id is null or p_event_type not in ('expenditure_liquidation','payment_settlement') then raise exception 'Origem ou tipo de lançamento inválido.' using errcode='22023';end if;
  select * into v_map from accounting.operational_posting_mappings where organization_id=p_organization_id and event_type=p_event_type and active;
  if not found then raise exception 'MAPEAMENTO_CONTABILISTICO_EM_FALTA';end if;
  v_debit:=v_map.debit_account_id;v_credit:=v_map.credit_account_id;v_journal:=v_map.journal_id;
  if p_event_type='expenditure_liquidation' then
   select expenditure_date,gross_amount,description into v_date,v_amount,v_description from budget.expenditures where id=p_source_id and organization_id=p_organization_id and status='liquidated';
   if not found then raise exception 'A despesa deve estar liquidada antes de gerar o lançamento.';end if;
   v_source_type:='budget_expenditure_liquidation';
  else
   select po.paid_at::date,po.amount,'Pagamento da ordem '||po.payment_order_number||' — '||po.beneficiary_name into v_date,v_amount,v_description
   from budget.payment_orders po where po.id=p_source_id and po.organization_id=p_organization_id and po.status='paid';
   if not found then raise exception 'A ordem de pagamento deve estar registada como paga.';end if;
   if not exists(select 1 from accounting.bank_reconciliation_lines br where br.organization_id=p_organization_id and br.matched_payment_order_id=p_source_id and br.reconciliation_status='matched') then raise exception 'A ordem de pagamento necessita de conciliação bancária antes do lançamento.';end if;
   v_source_type:='budget_payment_settlement';
  end if;
  select id,status into v_entry_id,v_entry_status from accounting.entries where organization_id=p_organization_id and source_type=v_source_type and source_id=p_source_id;
  if found then return jsonb_build_object('success',true,'already_exists',true,'entry_id',v_entry_id,'status',v_entry_status);end if;
  select id into v_period from accounting.periods where organization_id=p_organization_id and status='open' and v_date between starts_on and ends_on order by starts_on desc limit 1;
  if v_period is null then raise exception 'Não existe período contabilístico aberto para a data da operação.';end if;
  v_result:=accounting.create_entry_internal(p_organization_id,jsonb_build_object(
   'period_id',v_period,'journal_id',v_journal,'entry_date',v_date,'description',v_description,
   'source_type',v_source_type,'source_id',p_source_id,
   'lines',jsonb_build_array(
    jsonb_build_object('account_id',v_debit,'debit',v_amount,'credit',0,'description',v_description),
    jsonb_build_object('account_id',v_credit,'debit',0,'credit',v_amount,'description',v_description)
   )
  ));
  return jsonb_build_object('success',true,'already_exists',false,'source_type',v_source_type,'entry',v_result);
 else raise exception 'Acção não reconhecida.' using errcode='22023';
 end if;
end;$function$

