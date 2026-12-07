
create or replace function public.hospital_can_invite_professional(
  p_organization_id uuid,
  p_facility_id uuid,
  p_department_id uuid,
  p_actor_user_id uuid,
  p_professional_code text,
  p_role_key text
) returns boolean
language sql stable security definer
set search_path to 'pg_catalog','core','hospital'
as $function$
  select
    exists (
      select 1
      from core.organization_memberships m
      join core.roles ar on ar.id=m.role_id and ar.organization_id=m.organization_id
      join core.role_permissions rp on rp.role_id=m.role_id
      join core.permissions perm on perm.id=rp.permission_id
      where m.organization_id=p_organization_id
        and m.user_id=p_actor_user_id and m.membership_status='active'
        and perm.permission_code='professionals.manage'
        and (
          ar.role_key='group_owner'
          or (
            exists(select 1 from core.user_facilities uf where uf.organization_id=p_organization_id and uf.user_id=p_actor_user_id and uf.facility_id=p_facility_id)
            and exists(select 1 from core.user_departments ud where ud.organization_id=p_organization_id and ud.user_id=p_actor_user_id and ud.department_id=p_department_id)
          )
        )
    )
    and exists (
      select 1 from core.facilities f join core.departments d
        on d.facility_id=f.id and d.organization_id=f.organization_id
      where f.id=p_facility_id and f.organization_id=p_organization_id and f.status='active'
        and d.id=p_department_id and d.status='active'
    )
    and exists (
      select 1 from core.roles r where r.organization_id=p_organization_id
        and r.role_key=p_role_key and r.status='active'
        and r.role_key not in ('group_owner','hospital_admin')
    )
    and not exists (
      select 1 from hospital.professionals pr
      where pr.organization_id=p_organization_id and pr.professional_code=trim(p_professional_code)
    );
$function$;
revoke all on function public.hospital_can_invite_professional(uuid,uuid,uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.hospital_can_invite_professional(uuid,uuid,uuid,uuid,text,text) to service_role;
