-- Correct public budget read model calculations.
-- revised_amount stored on budget.appropriations is an adjustment to initial_amount.
-- The workspace's revised dotation is therefore initial_amount + revised_amount.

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
  (a.initial_amount + a.revised_amount)::numeric(18,2) as revised_amount,
  a.reserved_amount,
  a.committed_amount,
  a.liquidated_amount,
  a.paid_amount,
  greatest((a.initial_amount + a.revised_amount) - coalesce(a.reserved_amount,0),0) as unreserved_balance,
  greatest((a.initial_amount + a.revised_amount) - coalesce(a.committed_amount,0),0) as uncommitted_balance,
  greatest(coalesce(a.committed_amount,0) - coalesce(a.liquidated_amount,0),0) as committed_not_liquidated,
  greatest(coalesce(a.liquidated_amount,0) - coalesce(a.paid_amount,0),0) as liquidated_not_paid,
  case when (a.initial_amount + a.revised_amount) > 0
    then round((coalesce(a.paid_amount,0) / (a.initial_amount + a.revised_amount)) * 100, 2)
    else 0 end as execution_paid_pct,
  a.revised_amount as revision_delta_amount
from budget.appropriations a
join budget.programs p on p.id = a.program_id and p.organization_id = a.organization_id
left join budget.funding_sources fs on fs.id = a.funding_source_id and fs.organization_id = a.organization_id;

grant select on budget.v_appropriation_execution to authenticated;
