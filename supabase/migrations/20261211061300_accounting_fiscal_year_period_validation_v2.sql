-- NOVA HOSPITAL ERP
-- Accounting fiscal-year close preview: require all overlapping periods closed
-- Read-only preview; no financial entries or period statuses are changed.

create or replace function accounting.fiscal_year_close_preview_internal(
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
  v_draft_count integer;
  v_unbalanced_count integer;
  v_posted_count integer;
  v_total_debit numeric;
  v_total_credit numeric;
  v_period_count integer;
  v_open_period_count integer;
  v_result_accounts jsonb;
  v_carry_forward_accounts jsonb;
begin
  if auth.uid() is null
     or not core.is_org_member(p_organization_id)
     or not (
       core.has_org_permission(p_organization_id, 'accounting.read')
       or core.has_org_permission(p_organization_id, 'accounting.manage')
       or core.has_org_permission(p_organization_id, 'accounting.period.close')
     ) then
    raise exception 'ACCOUNTING_FISCAL_CLOSE_ACCESS_REQUIRED'
      using errcode = '42501';
  end if;

  if p_start_date is null
     or p_end_date is null
     or p_start_date > p_end_date
     or p_end_date - p_start_date > 366 then
    raise exception 'INVALID_FISCAL_YEAR_RANGE'
      using errcode = '22023';
  end if;

  select count(*),
         count(*) filter (where p.status <> 'closed')
    into v_period_count, v_open_period_count
  from accounting.periods p
  where p.organization_id = p_organization_id
    and p.starts_on <= p_end_date
    and p.ends_on >= p_start_date;

  select count(*) into v_draft_count
  from accounting.entries e
  where e.organization_id = p_organization_id
    and e.entry_date between p_start_date and p_end_date
    and e.status = 'draft';

  select count(*), coalesce(sum(e.total_debit), 0), coalesce(sum(e.total_credit), 0)
    into v_posted_count, v_total_debit, v_total_credit
  from accounting.entries e
  where e.organization_id = p_organization_id
    and e.entry_date between p_start_date and p_end_date
    and e.status = 'posted';

  select count(*) into v_unbalanced_count
  from accounting.entries e
  where e.organization_id = p_organization_id
    and e.entry_date between p_start_date and p_end_date
    and e.status = 'posted'
    and (
      round(e.total_debit, 2) <> round(e.total_credit, 2)
      or round(e.total_debit, 2) <> round(coalesce((
        select sum(l.debit) from accounting.entry_lines l
        where l.organization_id = e.organization_id and l.entry_id = e.id
      ), 0), 2)
      or round(e.total_credit, 2) <> round(coalesce((
        select sum(l.credit) from accounting.entry_lines l
        where l.organization_id = e.organization_id and l.entry_id = e.id
      ), 0), 2)
    );

  select coalesce(jsonb_agg(jsonb_build_object(
    'account_id', x.account_id, 'account_code', x.account_code,
    'account_name', x.account_name, 'account_class', x.account_class,
    'debit', x.debit, 'credit', x.credit,
    'net_balance', case when x.normal_balance = 'debit'
      then x.debit - x.credit else x.credit - x.debit end
  ) order by x.account_code), '[]'::jsonb)
  into v_result_accounts
  from (
    select a.id account_id, a.account_code, a.account_name, a.account_class,
           a.normal_balance, coalesce(sum(l.debit), 0) debit,
           coalesce(sum(l.credit), 0) credit
    from accounting.accounts a
    join accounting.entry_lines l on l.account_id = a.id and l.organization_id = a.organization_id
    join accounting.entries e on e.id = l.entry_id and e.organization_id = l.organization_id
    where a.organization_id = p_organization_id and e.status = 'posted'
      and e.entry_date between p_start_date and p_end_date
      and a.account_class in (6, 7)
    group by a.id, a.account_code, a.account_name, a.account_class, a.normal_balance
  ) x;

  select coalesce(jsonb_agg(jsonb_build_object(
    'account_id', x.account_id, 'account_code', x.account_code,
    'account_name', x.account_name, 'account_class', x.account_class,
    'debit', x.debit, 'credit', x.credit,
    'net_balance', case when x.normal_balance = 'debit'
      then x.debit - x.credit else x.credit - x.debit end
  ) order by x.account_code), '[]'::jsonb)
  into v_carry_forward_accounts
  from (
    select a.id account_id, a.account_code, a.account_name, a.account_class,
           a.normal_balance, coalesce(sum(l.debit), 0) debit,
           coalesce(sum(l.credit), 0) credit
    from accounting.accounts a
    join accounting.entry_lines l on l.account_id = a.id and l.organization_id = a.organization_id
    join accounting.entries e on e.id = l.entry_id and e.organization_id = l.organization_id
    where a.organization_id = p_organization_id and e.status = 'posted'
      and e.entry_date <= p_end_date and a.account_class between 1 and 5
    group by a.id, a.account_code, a.account_name, a.account_class, a.normal_balance
    having coalesce(sum(l.debit), 0) <> 0 or coalesce(sum(l.credit), 0) <> 0
  ) x;

  return jsonb_build_object(
    'organization_id', p_organization_id,
    'fiscal_year', jsonb_build_object('starts_on', p_start_date, 'ends_on', p_end_date),
    'periods', jsonb_build_object(
      'overlapping_periods', v_period_count,
      'not_closed', v_open_period_count,
      'all_periods_closed', (v_period_count > 0 and v_open_period_count = 0)
    ),
    'entries', jsonb_build_object(
      'posted', v_posted_count, 'draft', v_draft_count,
      'unbalanced', v_unbalanced_count, 'total_debit', v_total_debit,
      'total_credit', v_total_credit,
      'difference', round(v_total_debit - v_total_credit, 2)
    ),
    'result_accounts_to_review', v_result_accounts,
    'balance_accounts_candidate_for_opening', v_carry_forward_accounts,
    'ready_for_accountant_review', (
      v_period_count > 0 and v_open_period_count = 0
      and v_draft_count = 0 and v_unbalanced_count = 0
      and round(v_total_debit, 2) = round(v_total_credit, 2)
    ),
    'posted_closing_entries', false,
    'opening_entries_created', false,
    'notes', jsonb_build_array(
      'Pré-visualização: não encerra o exercício nem altera lançamentos.',
      'A classificação das contas de resultados e patrimoniais deve ser confirmada no plano de contas adoptado pela instituição.',
      'O transporte considera apenas contas das classes 1 a 5; a classificação deve ser validada pelo contabilista.',
      'O apuramento fiscal, reservas, resultados transitados e lançamentos de abertura exigem validação contabilística antes da automatização.'
    ),
    'generated_at', now()
  );
end;
$function$;

revoke all on function accounting.fiscal_year_close_preview_internal(uuid,date,date) from public;
grant execute on function accounting.fiscal_year_close_preview_internal(uuid,date,date) to authenticated;
