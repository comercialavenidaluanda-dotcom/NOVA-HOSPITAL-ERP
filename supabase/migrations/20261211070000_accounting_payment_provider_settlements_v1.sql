-- NOVA HOSPITAL ERP | POS, mobile money, insurer and reference settlement control
create table if not exists accounting.payment_settlement_batches (
 id uuid primary key default gen_random_uuid(), organization_id uuid not null references core.organizations(id) on delete restrict,
 channel text not null check(channel in ('card','mobile_money','insurance','reference')), provider_name text not null,
 provider_reference text not null, settlement_date date not null, currency_code text not null default 'AOA',
 gross_amount numeric(18,2) not null check(gross_amount>0), commission_amount numeric(18,2) not null default 0 check(commission_amount>=0),
 other_deductions numeric(18,2) not null default 0 check(other_deductions>=0),
 net_amount numeric(18,2) generated always as (gross_amount-commission_amount-other_deductions) stored,
 status text not null default 'draft' check(status in ('draft','submitted','settled','rejected')),
 bank_reference text, notes text, created_by uuid not null references auth.users(id), created_at timestamptz not null default now(),
 settled_by uuid references auth.users(id), settled_at timestamptz, unique(organization_id,id),
 unique(organization_id,channel,provider_name,provider_reference),
 check(commission_amount+other_deductions<=gross_amount),
 check((status='settled' and settled_by is not null and settled_at is not null) or status<>'settled')
);
create table if not exists accounting.payment_settlement_items (
 id uuid primary key default gen_random_uuid(), organization_id uuid not null references core.organizations(id) on delete restrict,
 batch_id uuid not null, payment_id uuid not null, allocated_amount numeric(18,2) not null check(allocated_amount>0),
 created_at timestamptz not null default now(),
 foreign key(organization_id,batch_id) references accounting.payment_settlement_batches(organization_id,id) on delete restrict,
 foreign key(organization_id,payment_id) references finance.payments(organization_id,id) on delete restrict,
 unique(organization_id,batch_id,payment_id)
);
create index if not exists payment_settlement_batches_org_date_idx on accounting.payment_settlement_batches(organization_id,settlement_date,status);
create index if not exists payment_settlement_items_payment_idx on accounting.payment_settlement_items(organization_id,payment_id);
alter table accounting.payment_settlement_batches enable row level security;
alter table accounting.payment_settlement_batches force row level security;
alter table accounting.payment_settlement_items enable row level security;
alter table accounting.payment_settlement_items force row level security;
create policy payment_settlement_batches_read on accounting.payment_settlement_batches for select to authenticated using(core.is_org_member(organization_id) and (core.has_org_permission(organization_id,'finance.read') or core.has_org_permission(organization_id,'finance.manage')));
create policy payment_settlement_batches_manage on accounting.payment_settlement_batches for all to authenticated using(core.is_org_member(organization_id) and core.has_org_permission(organization_id,'finance.manage')) with check(core.is_org_member(organization_id) and core.has_org_permission(organization_id,'finance.manage'));
create policy payment_settlement_items_read on accounting.payment_settlement_items for select to authenticated using(core.is_org_member(organization_id) and (core.has_org_permission(organization_id,'finance.read') or core.has_org_permission(organization_id,'finance.manage')));
create policy payment_settlement_items_manage on accounting.payment_settlement_items for all to authenticated using(core.is_org_member(organization_id) and core.has_org_permission(organization_id,'finance.manage')) with check(core.is_org_member(organization_id) and core.has_org_permission(organization_id,'finance.manage'));
grant select,insert,update,delete on accounting.payment_settlement_batches,accounting.payment_settlement_items to authenticated;

create or replace function accounting.register_payment_settlement_batch_internal(
 p_organization_id uuid,p_channel text,p_provider_name text,p_provider_reference text,p_settlement_date date,p_currency_code text,
 p_gross_amount numeric,p_commission_amount numeric,p_other_deductions numeric,p_items jsonb,p_bank_reference text default null,p_notes text default null
) returns jsonb language plpgsql security invoker set search_path=''
as $function$
declare v_batch uuid; v_item jsonb; v_payment finance.payments%rowtype; v_alloc numeric(18,2); v_sum numeric(18,2):=0; v_existing numeric(18,2);
begin
 if auth.uid() is null or not core.is_org_member(p_organization_id) or not core.has_org_permission(p_organization_id,'finance.manage') then raise exception 'FINANCE_MANAGE_REQUIRED' using errcode='42501'; end if;
 if p_channel not in ('card','mobile_money','insurance','reference') or nullif(btrim(p_provider_name),'') is null or nullif(btrim(p_provider_reference),'') is null or p_settlement_date is null or p_currency_code is null or p_gross_amount<=0 or coalesce(p_commission_amount,0)<0 or coalesce(p_other_deductions,0)<0 or coalesce(p_commission_amount,0)+coalesce(p_other_deductions,0)>p_gross_amount or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'INVALID_SETTLEMENT_BATCH' using errcode='22023'; end if;
 insert into accounting.payment_settlement_batches(organization_id,channel,provider_name,provider_reference,settlement_date,currency_code,gross_amount,commission_amount,other_deductions,bank_reference,notes,created_by)
 values(p_organization_id,p_channel,btrim(p_provider_name),btrim(p_provider_reference),p_settlement_date,upper(p_currency_code),p_gross_amount,coalesce(p_commission_amount,0),coalesce(p_other_deductions,0),p_bank_reference,p_notes,auth.uid()) returning id into v_batch;
 for v_item in select value from jsonb_array_elements(p_items) loop
  if nullif(v_item->>'payment_id','') is null then raise exception 'SETTLEMENT_ITEM_PAYMENT_REQUIRED'; end if;
  v_alloc:=(v_item->>'allocated_amount')::numeric; if v_alloc<=0 then raise exception 'INVALID_SETTLEMENT_ALLOCATION'; end if;
  select * into v_payment from finance.payments p where p.organization_id=p_organization_id and p.id=(v_item->>'payment_id')::uuid for update;
  if not found or v_payment.status<>'posted' or v_payment.reversed_at is not null or v_payment.payment_method<>p_channel or upper(v_payment.currency_code)<>upper(p_currency_code) then raise exception 'PAYMENT_NOT_ELIGIBLE_FOR_SETTLEMENT'; end if;
  select coalesce(sum(i.allocated_amount),0) into v_existing from accounting.payment_settlement_items i join accounting.payment_settlement_batches b on b.organization_id=i.organization_id and b.id=i.batch_id where i.organization_id=p_organization_id and i.payment_id=v_payment.id and b.status<>'rejected';
  if v_existing+v_alloc>v_payment.amount then raise exception 'SETTLEMENT_ALLOCATION_EXCEEDS_PAYMENT'; end if;
  insert into accounting.payment_settlement_items(organization_id,batch_id,payment_id,allocated_amount) values(p_organization_id,v_batch,v_payment.id,v_alloc);
  v_sum:=v_sum+v_alloc;
 end loop;
 if round(v_sum,2)<>round(p_gross_amount,2) then raise exception 'SETTLEMENT_GROSS_DOES_NOT_MATCH_ALLOCATIONS'; end if;
 return jsonb_build_object('batch_id',v_batch,'gross_amount',v_sum,'commission_amount',coalesce(p_commission_amount,0),'other_deductions',coalesce(p_other_deductions,0),'net_amount',p_gross_amount-coalesce(p_commission_amount,0)-coalesce(p_other_deductions,0),'status','draft','settled_automatically',false);
end; $function$;
revoke all on function accounting.register_payment_settlement_batch_internal(uuid,text,text,text,date,text,numeric,numeric,numeric,jsonb,text,text) from public;
grant execute on function accounting.register_payment_settlement_batch_internal(uuid,text,text,text,date,text,numeric,numeric,numeric,jsonb,text,text) to authenticated;

create or replace function accounting.confirm_payment_settlement_batch_internal(p_organization_id uuid,p_batch_id uuid)
returns jsonb language plpgsql security invoker set search_path=''
as $function$
declare v_batch accounting.payment_settlement_batches%rowtype;
begin
 if auth.uid() is null or not core.is_org_member(p_organization_id) or not core.has_org_permission(p_organization_id,'finance.manage') then raise exception 'FINANCE_MANAGE_REQUIRED' using errcode='42501'; end if;
 select * into v_batch from accounting.payment_settlement_batches b where b.organization_id=p_organization_id and b.id=p_batch_id for update;
 if not found then raise exception 'SETTLEMENT_BATCH_NOT_FOUND'; end if;
 if v_batch.status not in ('draft','submitted') then raise exception 'SETTLEMENT_BATCH_NOT_CONFIRMABLE'; end if;
 update accounting.payment_settlement_batches set status='settled',settled_by=auth.uid(),settled_at=now() where organization_id=p_organization_id and id=p_batch_id;
 return jsonb_build_object('batch_id',p_batch_id,'status','settled','net_amount',v_batch.net_amount,'bank_reconciliation_required',true,'accounting_posting_performed',false);
end; $function$;
revoke all on function accounting.confirm_payment_settlement_batch_internal(uuid,uuid) from public;
grant execute on function accounting.confirm_payment_settlement_batch_internal(uuid,uuid) to authenticated;

create or replace function accounting.payment_settlement_workspace_internal(p_organization_id uuid,p_start_date date,p_end_date date)
returns jsonb language plpgsql security invoker set search_path=''
as $function$
declare v_batches jsonb; v_totals jsonb;
begin
 if auth.uid() is null or not core.is_org_member(p_organization_id) or not (core.has_org_permission(p_organization_id,'finance.read') or core.has_org_permission(p_organization_id,'finance.manage')) then raise exception 'FINANCE_READ_REQUIRED' using errcode='42501'; end if;
 if p_start_date is null or p_end_date is null or p_start_date>p_end_date or p_end_date-p_start_date>366 then raise exception 'INVALID_SETTLEMENT_DATE_RANGE' using errcode='22023'; end if;
 select coalesce(jsonb_agg(jsonb_build_object('batch_id',b.id,'channel',b.channel,'provider',b.provider_name,'provider_reference',b.provider_reference,'settlement_date',b.settlement_date,'currency_code',b.currency_code,'gross_amount',b.gross_amount,'commission_amount',b.commission_amount,'other_deductions',b.other_deductions,'net_amount',b.net_amount,'status',b.status,'bank_reference',b.bank_reference,'payment_count',coalesce(i.payment_count,0)) order by b.settlement_date desc,b.created_at desc),'[]'::jsonb) into v_batches
 from accounting.payment_settlement_batches b left join lateral(select count(*)::integer payment_count from accounting.payment_settlement_items si where si.organization_id=b.organization_id and si.batch_id=b.id) i on true
 where b.organization_id=p_organization_id and b.settlement_date between p_start_date and p_end_date;
 select jsonb_build_object('batch_count',count(*)::integer,'gross_amount',coalesce(sum(gross_amount),0),'commissions',coalesce(sum(commission_amount),0),'other_deductions',coalesce(sum(other_deductions),0),'net_amount',coalesce(sum(net_amount),0),'draft_count',count(*) filter(where status='draft'),'settled_count',count(*) filter(where status='settled')) into v_totals
 from accounting.payment_settlement_batches where organization_id=p_organization_id and settlement_date between p_start_date and p_end_date;
 return jsonb_build_object('period',jsonb_build_object('start_date',p_start_date,'end_date',p_end_date),'totals',v_totals,'batches',v_batches,'read_only',true,'accounting_posting_performed',false);
end; $function$;
revoke all on function accounting.payment_settlement_workspace_internal(uuid,date,date) from public;
grant execute on function accounting.payment_settlement_workspace_internal(uuid,date,date) to authenticated;
