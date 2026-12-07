
create index if not exists organization_registration_reviewed_by_idx
  on core.organization_registration_profiles (reviewed_by)
  where reviewed_by is not null;

create or replace function public.get_my_organizations()
returns jsonb
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_user_id uuid := auth.uid();
  v_result jsonb;
begin
  if v_user_id is null then
    raise exception 'Authentication required';
  end if;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'organization_id', o.id,
        'display_name', o.display_name,
        'legal_name', o.legal_name,
        'slug', o.slug,
        'organization_status', o.status,
        'membership_status', m.membership_status,
        'role_key', r.role_key,
        'role_name', r.display_name,
        'onboarding_completed', cap.onboarding_completed
      )
      order by o.display_name
    ),
    '[]'::jsonb
  )
  into v_result
  from core.organization_memberships m
  join core.organizations o on o.id = m.organization_id
  join core.roles r on r.id = m.role_id and r.organization_id = m.organization_id
  left join core.organization_capacity_profiles cap
    on cap.organization_id = o.id
  where m.user_id = v_user_id
    and m.membership_status = 'active'
    and o.status = 'active'
    and r.status = 'active';

  return v_result;
end;
$function$;

revoke all on function public.get_my_organizations() from public, anon;
grant execute on function public.get_my_organizations() to authenticated;
