-- NOVA HOSPITAL ERP
-- Read-only control workspace for finance payments versus accounting entries.
-- Does not create, alter, reverse or post payments/journals.

create or replace function accounting.finance_receipts_integration_workspace_internal(
 p_organization_id uuid,p_start_date date,p_end_date date
)
returns jsonb language plpgsql security invoker set search_path=''
as $function$
declare v_methods jsonb; v_totals jsonb; v_unlinked jsonb;
begin
 if auth.uid() is null or not core.is_org_member(p_organization_id)
    or not core.has_org_permission(p_organization_id,'finance.read')
    or not core.has_org_permission(p_organization_id,'accounting.read') then
  raise exception 'FINANCE_ACCOUNTING_READ_REQUIRED' using errcode='42501'; end if;
 if p_start_date is null or p_end_date is null or p_start_date>p_end_date or p_end_date-p_start_date>366 then
  raise exception 'INVALID_FINANCE_RECEIPTS_DATE_RANGE' using errcode='22023'; end if;

 select coalesce(jsonb_agg(jsonb_build_object('payment_method',x.payment_method,
 'payment_count',x.payment_count,'total_amount',x.total_amount,'accounting_entries',x.accounting_entries,
 'pending_accounting',x.payment_count-x.accounting_entries,'cash_movement_count',x.cash_movement_count)
 order by x.payment_method),'[]'::jsonb) into v_methods
 from (select p.payment_method,count(*)::integer payment_count,coalesce(sum(p.amount),0)::numeric(18,2) total_amount,
 count(*) filter(where exists(select 1 from accounting.entries e where e.organization_id=p.organization_id
 and e.source_type='finance_payment' and e.source_id=p.id))::integer accounting_entries,
 count(*) filter(where exists(select 1 from finance.cash_movements cm where cm.organization_id=p.organization_id and cm.payment_id=p.id))::integer cash_movement_count
 from finance.payments p where p.organization_id=p_organization_id and p.status='posted' and p.reversed_at is null
 and p.received_at::date between p_start_date and p_end_date group by p.payment_method) x;

 select jsonb_build_object('payment_count',count(*)::integer,'total_received',coalesce(sum(p.amount),0)::numeric(18,2),
 'linked_to_invoice',count(*) filter(where p.invoice_id is not null)::integer,
 'without_invoice',count(*) filter(where p.invoice_id is null)::integer,
 'without_accounting_entry',count(*) filter(where not exists(select 1 from accounting.entries e
 where e.organization_id=p.organization_id and e.source_type='finance_payment' and e.source_id=p.id))::integer,
 'reversed_excluded',(select count(*)::integer from finance.payments rp where rp.organization_id=p_organization_id
 and rp.status='reversed' and rp.received_at::date between p_start_date and p_end_date))
 into v_totals from finance.payments p where p.organization_id=p_organization_id and p.status='posted'
 and p.reversed_at is null and p.received_at::date between p_start_date and p_end_date;

 select coalesce(jsonb_agg(jsonb_build_object('payment_id',p.id,'invoice_id',p.invoice_id,
 'received_at',p.received_at,'payment_method',p.payment_method,'amount',p.amount,'currency_code',p.currency_code,
 'payment_reference',p.payment_reference,'has_accounting_entry',exists(select 1 from accounting.entries e
 where e.organization_id=p.organization_id and e.source_type='finance_payment' and e.source_id=p.id),
 'has_cash_movement',exists(select 1 from finance.cash_movements cm where cm.organization_id=p.organization_id and cm.payment_id=p.id))
 order by p.received_at,p.id),'[]'::jsonb) into v_unlinked
 from finance.payments p where p.organization_id=p_organization_id and p.status='posted' and p.reversed_at is null
 and p.received_at::date between p_start_date and p_end_date and (
 not exists(select 1 from accounting.entries e where e.organization_id=p.organization_id and e.source_type='finance_payment' and e.source_id=p.id)
 or (p.payment_method='cash' and not exists(select 1 from finance.cash_movements cm where cm.organization_id=p.organization_id and cm.payment_id=p.id)));

 return jsonb_build_object('organization_id',p_organization_id,
 'period',jsonb_build_object('start_date',p_start_date,'end_date',p_end_date),
 'totals',coalesce(v_totals,'{}'::jsonb),'by_payment_method',v_methods,'exceptions',v_unlinked,
 'read_only',true,'posting_performed',false,'generated_at',now());
end; $function$;
revoke all on function accounting.finance_receipts_integration_workspace_internal(uuid,date,date) from public;
grant execute on function accounting.finance_receipts_integration_workspace_internal(uuid,date,date) to authenticated;
