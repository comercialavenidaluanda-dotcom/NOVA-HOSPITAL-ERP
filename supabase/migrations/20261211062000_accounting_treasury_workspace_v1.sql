-- NOVA HOSPITAL ERP: read-only treasury workspace
-- Summarises funding receipts, payment orders and bank reconciliation.
-- Does not calculate an available bank balance or modify financial records.

create or replace function accounting.treasury_workspace_internal(
  p_organization_id uuid,
  p_start_date date,
  p_end_date date
)
returns jsonb
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_funding jsonb;
  v_payments jsonb;
  v_bank jsonb;
begin
  if auth.uid() is null
     or not core.is_org_member(p_organization_id)
     or not (
       core.has_org_permission(p_organization_id, 'accounting.read')
       or core.has_org_permission(p_organization_id, 'accounting.manage')
       or core.has_org_permission(p_organization_id, 'finance.read')
       or core.has_org_permission(p_organization_id, 'finance.manage')
     ) then
    raise exception 'TREASURY_ACCESS_REQUIRED' using errcode = '42501';
  end if;

  if p_start_date is null or p_end_date is null
     or p_start_date > p_end_date
     or p_end_date - p_start_date > 366 then
    raise exception 'INVALID_TREASURY_DATE_RANGE' using errcode = '22023';
  end if;

  select jsonb_build_object(
    'registered_count', count(*) filter (where r.status='registered'),
    'confirmed_count', count(*) filter (where r.status='confirmed'),
    'registered_amount', coalesce(sum(r.amount) filter (where r.status='registered'),0),
    'confirmed_amount', coalesce(sum(r.amount) filter (where r.status='confirmed'),0),
    'by_source', coalesce((
      select jsonb_agg(jsonb_build_object(
        'source_id',s.funding_source_id,'source_name',fs.source_name,
        'currency_code',s.currency_code,'confirmed_amount',s.confirmed_amount,
        'pending_amount',s.pending_amount
      ) order by fs.source_name)
      from (
        select funding_source_id,currency_code,
          coalesce(sum(amount) filter (where status='confirmed'),0) confirmed_amount,
          coalesce(sum(amount) filter (where status='registered'),0) pending_amount
        from budget.funding_receipts
        where organization_id=p_organization_id
          and receipt_date between p_start_date and p_end_date
        group by funding_source_id,currency_code
      ) s
      join budget.funding_sources fs
        on fs.id=s.funding_source_id and fs.organization_id=p_organization_id
    ),'[]'::jsonb)
  ) into v_funding
  from budget.funding_receipts r
  where r.organization_id=p_organization_id
    and r.receipt_date between p_start_date and p_end_date;

  select jsonb_build_object(
    'authorized_count',count(*) filter (where p.status='authorized'),
    'paid_count',count(*) filter (where p.status='paid'),
    'authorized_amount',coalesce(sum(p.amount) filter (where p.status='authorized'),0),
    'paid_amount',coalesce(sum(p.amount) filter (where p.status='paid'),0),
    'overdue_authorized_count',count(*) filter (
      where p.status='authorized' and p.due_date < current_date
    ),
    'by_method',coalesce((
      select jsonb_agg(jsonb_build_object(
        'payment_method',m.payment_method,'status',m.status,
        'count',m.order_count,'amount',m.total_amount
      ) order by m.payment_method,m.status)
      from (
        select payment_method,status,count(*) order_count,sum(amount) total_amount
        from budget.payment_orders
        where organization_id=p_organization_id
          and (
            (status='paid' and paid_at::date between p_start_date and p_end_date)
            or (status<>'paid' and due_date between p_start_date and p_end_date)
          )
        group by payment_method,status
      ) m
    ),'[]'::jsonb)
  ) into v_payments
  from budget.payment_orders p
  where p.organization_id=p_organization_id
    and (
      (p.status='paid' and p.paid_at::date between p_start_date and p_end_date)
      or (p.status<>'paid' and p.due_date between p_start_date and p_end_date)
    );

  select jsonb_build_object(
    'unmatched_count',count(*) filter (where b.reconciliation_status='unmatched'),
    'matched_count',count(*) filter (where b.reconciliation_status='matched'),
    'ignored_count',count(*) filter (where b.reconciliation_status='ignored'),
    'unmatched_debits',coalesce(sum(b.debit_amount) filter (where b.reconciliation_status='unmatched'),0),
    'unmatched_credits',coalesce(sum(b.credit_amount) filter (where b.reconciliation_status='unmatched'),0),
    'matched_debits',coalesce(sum(b.debit_amount) filter (where b.reconciliation_status='matched'),0),
    'matched_credits',coalesce(sum(b.credit_amount) filter (where b.reconciliation_status='matched'),0)
  ) into v_bank
  from accounting.bank_reconciliation_lines b
  where b.organization_id=p_organization_id
    and b.transaction_date between p_start_date and p_end_date;

  return jsonb_build_object(
    'organization_id',p_organization_id,
    'period',jsonb_build_object('start_date',p_start_date,'end_date',p_end_date),
    'funding_receipts',coalesce(v_funding,'{}'::jsonb),
    'payment_orders',coalesce(v_payments,'{}'::jsonb),
    'bank_reconciliation',coalesce(v_bank,'{}'::jsonb),
    'cash_position_warning','Painel de movimentos registados; não representa saldo bancário disponível sem saldos iniciais e extractos completos.',
    'read_only',true,
    'generated_at',now()
  );
end;
$function$;

revoke all on function accounting.treasury_workspace_internal(uuid,date,date) from public;
grant execute on function accounting.treasury_workspace_internal(uuid,date,date) to authenticated;
