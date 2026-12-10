-- Read models for public-sector hospital budget execution.
-- Views use security_invoker so the caller's table RLS remains effective.

create or replace view budget.v_appropriation_execution
with (security_invoker = true)
as
select
  a.id as appropriation_id,
  a.organization_id,
  a.appropriation_code,
  a.description as appropriation_description,
  a.status as appropriation_status,
  p.id as program_id,
  p.fiscal_year,
  p.program_code,
  p.program_name,
  p.functional_classification,
  p.economic_classification,
  p.cost_center_code,
  p.facility_id,
  fs.id as funding_source_id,
  fs.source_code,
  fs.source_name,
  a.initial_amount,
  a.revised_amount,
  a.reserved_amount,
  a.committed_amount,
  a.liquidated_amount,
  a.paid_amount,
  greatest(coalesce(a.revised_amount,0) - coalesce(a.reserved_amount,0),0) as unreserved_balance,
  greatest(coalesce(a.revised_amount,0) - coalesce(a.committed_amount,0),0) as uncommitted_balance,
  greatest(coalesce(a.committed_amount,0) - coalesce(a.liquidated_amount,0),0) as committed_not_liquidated,
  greatest(coalesce(a.liquidated_amount,0) - coalesce(a.paid_amount,0),0) as liquidated_not_paid,
  case when coalesce(a.revised_amount,0) > 0
    then round((coalesce(a.paid_amount,0) / a.revised_amount) * 100, 2)
    else 0 end as execution_paid_pct
from budget.appropriations a
join budget.programs p on p.id = a.program_id and p.organization_id = a.organization_id
left join budget.funding_sources fs on fs.id = a.funding_source_id and fs.organization_id = a.organization_id;

create or replace view budget.v_funding_receipts_summary
with (security_invoker = true)
as
select
  fs.organization_id,
  fs.id as funding_source_id,
  fs.source_code,
  fs.source_name,
  fs.source_type,
  count(fr.id) filter (where fr.status = 'confirmed') as confirmed_receipts_count,
  coalesce(sum(fr.amount) filter (where fr.status = 'confirmed'),0) as confirmed_received_amount,
  count(fr.id) filter (where fr.status <> 'confirmed') as pending_receipts_count,
  coalesce(sum(fr.amount) filter (where fr.status <> 'confirmed'),0) as pending_receipt_amount
from budget.funding_sources fs
left join budget.funding_receipts fr
  on fr.funding_source_id = fs.id
 and fr.organization_id = fs.organization_id
group by fs.organization_id, fs.id, fs.source_code, fs.source_name, fs.source_type;

grant select on budget.v_appropriation_execution to authenticated;
grant select on budget.v_funding_receipts_summary to authenticated;
