-- NOVA HOSPITAL ERP
-- Read-only controls before accounting recognition of provider settlement batches.
-- No journal entries are created or posted by this function.

create or replace function accounting.payment_settlement_posting_preview_internal(
  p_organization_id uuid,
  p_start_date date,
  p_end_date date
) returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_result jsonb;
begin
  if auth.uid() is null then
    raise exception 'Authentication required';
  end if;
  if not core.is_org_member(p_organization_id, auth.uid()) then
    raise exception 'Organization membership required';
  end if;
  if not (
    core.has_permission(p_organization_id, auth.uid(), 'accounting.read')
    or core.has_permission(p_organization_id, auth.uid(), 'accounting.manage')
    or core.has_permission(p_organization_id, auth.uid(), 'accounting.post')
  ) then
    raise exception 'Insufficient accounting permission';
  end if;
  if p_start_date is null or p_end_date is null
     or p_end_date < p_start_date
     or p_end_date - p_start_date > 366 then
    raise exception 'Invalid date range (maximum 366 days)';
  end if;

  select jsonb_build_object(
    'organization_id', p_organization_id,
    'start_date', p_start_date,
    'end_date', p_end_date,
    'read_only', true,
    'entries_created', false,
    'entries_posted', false,
    'batch_count', count(*),
    'settled_count', count(*) filter (where b.status = 'settled'),
    'bank_matched_count', count(*) filter (where br.id is not null),
    'ready_for_mapping_count', count(*) filter (
      where b.status = 'settled'
        and br.id is not null
        and br.credit_amount = b.net_amount
        and coalesce(i.allocated_total,0) = b.gross_amount
        and b.net_amount = b.gross_amount - b.commission_amount - b.other_deductions
        and exists (
          select 1 from accounting.periods p
          where p.organization_id = b.organization_id
            and p.status = 'open'
            and b.settlement_date between p.starts_on and p.ends_on
        )
        and not exists (
          select 1 from accounting.entries e
          where e.organization_id = b.organization_id
            and e.source_type = 'payment_settlement_batch'
            and e.source_id = b.id
        )
    ),
    'gross_total', coalesce(sum(b.gross_amount),0),
    'commission_total', coalesce(sum(b.commission_amount),0),
    'deductions_total', coalesce(sum(b.other_deductions),0),
    'net_total', coalesce(sum(b.net_amount),0),
    'batches', coalesce(jsonb_agg(
      jsonb_build_object(
        'batch_id', b.id,
        'channel', b.channel,
        'provider', b.provider_name,
        'provider_reference', b.provider_reference,
        'settlement_date', b.settlement_date,
        'currency_code', b.currency_code,
        'gross_amount', b.gross_amount,
        'commission_amount', b.commission_amount,
        'other_deductions', b.other_deductions,
        'net_amount', b.net_amount,
        'allocated_payments_total', coalesce(i.allocated_total,0),
        'bank_matched', br.id is not null,
        'bank_credit_amount', br.credit_amount,
        'bank_reference', br.bank_transaction_reference,
        'open_period_available', exists (
          select 1 from accounting.periods p
          where p.organization_id = b.organization_id
            and p.status = 'open'
            and b.settlement_date between p.starts_on and p.ends_on
        ),
        'already_has_accounting_entry', exists (
          select 1 from accounting.entries e
          where e.organization_id = b.organization_id
            and e.source_type = 'payment_settlement_batch'
            and e.source_id = b.id
        ),
        'control_status', case
          when b.status <> 'settled' then 'not_settled'
          when coalesce(i.allocated_total,0) <> b.gross_amount then 'allocation_mismatch'
          when b.net_amount <> b.gross_amount - b.commission_amount - b.other_deductions then 'net_amount_mismatch'
          when br.id is null then 'awaiting_bank_reconciliation'
          when br.credit_amount <> b.net_amount then 'bank_amount_mismatch'
          when not exists (
            select 1 from accounting.periods p
            where p.organization_id = b.organization_id
              and p.status = 'open'
              and b.settlement_date between p.starts_on and p.ends_on
          ) then 'no_open_accounting_period'
          when exists (
            select 1 from accounting.entries e
            where e.organization_id = b.organization_id
              and e.source_type = 'payment_settlement_batch'
              and e.source_id = b.id
          ) then 'already_accounted'
          else 'ready_for_accountant_mapping'
        end
      ) order by b.settlement_date, b.created_at
    ), '[]'::jsonb)
  )
  into v_result
  from accounting.payment_settlement_batches b
  left join lateral (
    select sum(si.allocated_amount) as allocated_total
    from accounting.payment_settlement_items si
    where si.organization_id = b.organization_id
      and si.batch_id = b.id
  ) i on true
  left join accounting.bank_reconciliation_lines br
    on br.organization_id = b.organization_id
   and br.matched_settlement_batch_id = b.id
   and br.reconciliation_status = 'matched'
  where b.organization_id = p_organization_id
    and b.settlement_date between p_start_date and p_end_date;

  return v_result;
end;
$$;

revoke all on function accounting.payment_settlement_posting_preview_internal(uuid,date,date) from public;
grant execute on function accounting.payment_settlement_posting_preview_internal(uuid,date,date) to authenticated;
