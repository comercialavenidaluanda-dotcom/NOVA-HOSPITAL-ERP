-- Read-only budget workspace RPC. Approval and payment permissions are deliberately not assigned here.

insert into core.role_permissions (role_id, permission_id)
select r.id, p.id
from core.roles r
join core.permissions p on p.permission_code = 'budget.read'
where r.role_key in ('group_owner','hospital_admin','institution_admin')
  and not exists (
    select 1 from core.role_permissions rp
    where rp.role_id = r.id and rp.permission_id = p.id
  );

create or replace function public.api_budget_execution_workspace(p_organization_id uuid)
returns jsonb
language plpgsql
stable
security invoker
set search_path = public, budget, core, pg_temp
as $$
declare
  v_result jsonb;
begin
  if auth.uid() is null then
    raise exception 'Autenticação obrigatória.' using errcode = '28000';
  end if;
  if not core.has_org_permission(p_organization_id, 'budget.read') then
    raise exception 'Sem permissão para consultar o orçamento.' using errcode = '42501';
  end if;

  select jsonb_build_object(
    'appropriations', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.fiscal_year desc, x.program_code asc)
      from budget.v_appropriation_execution x
      where x.organization_id = p_organization_id
    ), '[]'::jsonb),
    'funding_sources', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.source_code asc)
      from budget.v_funding_receipts_summary x
      where x.organization_id = p_organization_id
    ), '[]'::jsonb)
  ) into v_result;

  return v_result;
end;
$$;

revoke all on function public.api_budget_execution_workspace(uuid) from public, anon;
grant execute on function public.api_budget_execution_workspace(uuid) to authenticated;
