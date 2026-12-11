-- Configurable accounting mappings for non-cash/non-transfer payment methods.
-- Never posts automatically: generated accounting entries remain draft.
create table if not exists accounting.finance_payment_posting_mappings (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null references core.organizations(id) on delete restrict,
 payment_method text not null check(payment_method in ('card','reference','mobile_money','insurance','other')),
 debit_account_id uuid not null, credit_account_id uuid not null,
 journal_id uuid not null references accounting.journals(id),
 active boolean not null default true, requires_settlement_reference boolean not null default false,
 created_by uuid not null references auth.users(id), created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(), unique(organization_id,payment_method),
 foreign key(organization_id,debit_account_id) references accounting.accounts(organization_id,id),
 foreign key(organization_id,credit_account_id) references accounting.accounts(organization_id,id),
 check(debit_account_id<>credit_account_id)
);
alter table accounting.finance_payment_posting_mappings enable row level security;
alter table accounting.finance_payment_posting_mappings force row level security;
create policy finance_payment_mapping_read on accounting.finance_payment_posting_mappings for select to authenticated
 using(core.is_org_member(organization_id) and (core.has_org_permission(organization_id,'accounting.read') or core.has_org_permission(organization_id,'accounting.manage')));
create policy finance_payment_mapping_manage on accounting.finance_payment_posting_mappings for all to authenticated
 using(core.is_org_member(organization_id) and core.has_org_permission(organization_id,'accounting.manage'))
 with check(core.is_org_member(organization_id) and core.has_org_permission(organization_id,'accounting.manage'));
grant select,insert,update,delete on accounting.finance_payment_posting_mappings to authenticated;

create or replace function accounting.save_finance_payment_posting_mapping_internal(
 p_organization_id uuid,p_payment_method text,p_debit_account_id uuid,p_credit_account_id uuid,
 p_journal_id uuid,p_requires_settlement_reference boolean default false
) returns jsonb language plpgsql security invoker set search_path=''
as $function$
declare v_mapping_id uuid;
begin
 if auth.uid() is null or not core.is_org_member(p_organization_id) or not core.has_org_permission(p_organization_id,'accounting.manage') then
  raise exception 'ACCOUNTING_MANAGE_REQUIRED' using errcode='42501'; end if;
 if p_payment_method not in ('card','reference','mobile_money','insurance','other') then
  raise exception 'UNSUPPORTED_PAYMENT_METHOD_FOR_MAPPING' using errcode='22023'; end if;
 if p_debit_account_id=p_credit_account_id then raise exception 'INVALID_ACCOUNT_MAPPING' using errcode='22023'; end if;
 if not exists(select 1 from accounting.accounts a where a.organization_id=p_organization_id and a.id=p_debit_account_id and a.active and a.is_postable and a.account_class=4) then
  raise exception 'DEBIT_ACCOUNT_MUST_BE_ACTIVE_POSTABLE_CLASS_4' using errcode='22023'; end if;
 if not exists(select 1 from accounting.accounts a where a.organization_id=p_organization_id and a.id=p_credit_account_id and a.active and a.is_postable and a.account_class=3) then
  raise exception 'CREDIT_ACCOUNT_MUST_BE_ACTIVE_POSTABLE_CLASS_3' using errcode='22023'; end if;
 if not exists(select 1 from accounting.journals j where j.organization_id=p_organization_id and j.id=p_journal_id and j.active) then
  raise exception 'ACTIVE_JOURNAL_REQUIRED' using errcode='22023'; end if;
 insert into accounting.finance_payment_posting_mappings(organization_id,payment_method,debit_account_id,credit_account_id,journal_id,requires_settlement_reference,active,created_by,updated_at)
 values(p_organization_id,p_payment_method,p_debit_account_id,p_credit_account_id,p_journal_id,coalesce(p_requires_settlement_reference,false),true,auth.uid(),now())
 on conflict(organization_id,payment_method) do update set debit_account_id=excluded.debit_account_id,
 credit_account_id=excluded.credit_account_id,journal_id=excluded.journal_id,
 requires_settlement_reference=excluded.requires_settlement_reference,active=true,updated_at=now()
 returning id into v_mapping_id;
 return jsonb_build_object('mapping_id',v_mapping_id,'payment_method',p_payment_method,'saved',true);
end; $function$;
revoke all on function accounting.save_finance_payment_posting_mapping_internal(uuid,text,uuid,uuid,uuid,boolean) from public;
grant execute on function accounting.save_finance_payment_posting_mapping_internal(uuid,text,uuid,uuid,uuid,boolean) to authenticated;

create or replace function accounting.sync_configured_finance_payments_internal(p_organization_id uuid,p_start_date date,p_end_date date)
returns jsonb language plpgsql security invoker set search_path=''
as $function$
declare v_payment record; v_mapping record; v_period uuid; v_entry uuid;
 v_created integer:=0; v_duplicates integer:=0; v_missing_mapping integer:=0; v_missing_period integer:=0;
 v_missing_reference integer:=0; v_total numeric(18,2);
begin
 if auth.uid() is null or not core.is_org_member(p_organization_id) or not core.has_org_permission(p_organization_id,'accounting.post')
 or not core.has_org_permission(p_organization_id,'finance.read') then
  raise exception 'ACCOUNTING_POST_AND_FINANCE_READ_REQUIRED' using errcode='42501'; end if;
 if p_start_date is null or p_end_date is null or p_start_date>p_end_date or p_end_date-p_start_date>366 then
  raise exception 'INVALID_PAYMENT_SYNC_DATE_RANGE' using errcode='22023'; end if;
 for v_payment in select p.id,p.payment_method,p.amount,p.received_at,p.payment_reference,p.invoice_id
  from finance.payments p where p.organization_id=p_organization_id and p.status='posted' and p.reversed_at is null
  and p.payment_method in ('card','reference','mobile_money','insurance','other')
  and p.received_at::date between p_start_date and p_end_date order by p.received_at,p.id
 loop
  if v_payment.invoice_id is null or not exists(select 1 from accounting.entries e where e.organization_id=p_organization_id and e.source_type='finance_invoice' and e.source_id=v_payment.invoice_id) then
   v_missing_mapping:=v_missing_mapping+1; continue; end if;
  select * into v_mapping from accounting.finance_payment_posting_mappings m where m.organization_id=p_organization_id and m.payment_method=v_payment.payment_method and m.active;
  if not found then v_missing_mapping:=v_missing_mapping+1; continue; end if;
  if v_mapping.requires_settlement_reference and nullif(btrim(v_payment.payment_reference),'') is null then
   v_missing_reference:=v_missing_reference+1; continue; end if;
  if exists(select 1 from accounting.entries e where e.organization_id=p_organization_id and e.source_type='finance_payment' and e.source_id=v_payment.id) then
   v_duplicates:=v_duplicates+1; continue; end if;
  select id into v_period from accounting.periods where organization_id=p_organization_id and status='open'
   and v_payment.received_at::date between starts_on and ends_on order by starts_on desc limit 1;
  if v_period is null then v_missing_period:=v_missing_period+1; continue; end if;
  v_total:=round(v_payment.amount,2);
  if v_total<=0 then v_missing_mapping:=v_missing_mapping+1; continue; end if;
  insert into accounting.entries(organization_id,period_id,journal_id,entry_date,description,source_type,source_id,status,total_debit,total_credit,created_by)
  values(p_organization_id,v_period,v_mapping.journal_id,v_payment.received_at::date,'Integração de recebimento — '||v_payment.payment_method,
   'finance_payment',v_payment.id,'draft',v_total,v_total,auth.uid())
  on conflict(organization_id,source_type,source_id) where source_id is not null do nothing returning id into v_entry;
  if v_entry is null then v_duplicates:=v_duplicates+1; continue; end if;
  insert into accounting.entry_lines(organization_id,entry_id,account_id,line_number,description,debit,credit)
  values(p_organization_id,v_entry,v_mapping.debit_account_id,1,'Recebimento — '||v_payment.payment_method,v_total,0),
   (p_organization_id,v_entry,v_mapping.credit_account_id,2,'Regularização de cliente/entidade pagadora',0,v_total);
  v_created:=v_created+1;
 end loop;
 return jsonb_build_object('created_draft_entries',v_created,'duplicates_skipped',v_duplicates,
 'missing_mapping_or_invoice',v_missing_mapping,'missing_open_period',v_missing_period,
 'missing_required_reference',v_missing_reference,'posted_automatically',false,'status','draft_only');
end; $function$;
revoke all on function accounting.sync_configured_finance_payments_internal(uuid,date,date) from public;
grant execute on function accounting.sync_configured_finance_payments_internal(uuid,date,date) to authenticated;
