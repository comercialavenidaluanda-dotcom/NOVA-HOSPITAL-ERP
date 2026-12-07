
create or replace function api.provision_professional(
  p_organization_id uuid,p_facility_id uuid,p_department_id uuid,p_user_id uuid,p_actor_user_id uuid,
  p_professional_code text,p_full_name text,p_professional_type text,p_role_key text,
  p_specialty text default null,p_license_number text default null,p_license_issuer text default null,
  p_license_expires_on date default null,p_employment_type text default 'employee'
) returns uuid
language plpgsql security definer
set search_path to 'pg_catalog','core','hospital','audit','auth'
as $function$
declare
  v_professional_id uuid; v_role_id uuid; v_is_owner boolean; v_allowed boolean;
begin
  if p_actor_user_id is null or p_user_id is null then raise exception 'ACTOR_AND_USER_REQUIRED'; end if;
  if length(trim(coalesce(p_professional_code,'')))=0 or length(trim(coalesce(p_full_name,'')))=0 then
    raise exception 'PROFESSIONAL_CODE_AND_NAME_REQUIRED';
  end if;
  select exists(select 1 from core.organization_memberships m join core.roles r on r.id=m.role_id and r.organization_id=m.organization_id
    where m.organization_id=p_organization_id and m.user_id=p_actor_user_id and m.membership_status='active' and r.role_key='group_owner')
    into v_is_owner;
  select exists(select 1 from core.organization_memberships m join core.role_permissions rp on rp.role_id=m.role_id
    join core.permissions perm on perm.id=rp.permission_id
    where m.organization_id=p_organization_id and m.user_id=p_actor_user_id
      and m.membership_status='active' and perm.permission_code='professionals.manage') into v_allowed;
  if not v_allowed then raise exception 'PROFESSIONALS_MANAGE_REQUIRED'; end if;
  if not exists(select 1 from core.facilities f where f.id=p_facility_id and f.organization_id=p_organization_id and f.status='active')
    or not exists(select 1 from core.departments d where d.id=p_department_id and d.organization_id=p_organization_id
      and d.facility_id=p_facility_id and d.status='active') then raise exception 'FACILITY_OR_DEPARTMENT_INVALID'; end if;
  if not v_is_owner and not (
    exists(select 1 from core.user_facilities uf where uf.organization_id=p_organization_id and uf.user_id=p_actor_user_id and uf.facility_id=p_facility_id)
    and exists(select 1 from core.user_departments ud where ud.organization_id=p_organization_id and ud.user_id=p_actor_user_id and ud.department_id=p_department_id)
  ) then raise exception 'DEPARTMENT_SCOPE_REQUIRED'; end if;
  select id into v_role_id from core.roles where organization_id=p_organization_id and role_key=p_role_key and status='active';
  if v_role_id is null or p_role_key='group_owner' or (p_role_key='hospital_admin' and not v_is_owner) then
    raise exception 'INVALID_STAFF_ROLE';
  end if;
  if exists(select 1 from core.organization_memberships where organization_id=p_organization_id and user_id=p_user_id) then
    raise exception 'USER_ALREADY_MEMBER_OF_ORGANIZATION';
  end if;
  insert into core.user_profiles(user_id,full_name,status) values(p_user_id,trim(p_full_name),'active')
    on conflict(user_id) do update set full_name=excluded.full_name,updated_at=now();
  insert into core.organization_memberships(organization_id,user_id,role_id,membership_status,activated_at)
    values(p_organization_id,p_user_id,v_role_id,'active',now());
  insert into core.user_facilities(organization_id,user_id,facility_id,access_level) values(p_organization_id,p_user_id,p_facility_id,'assigned');
  insert into core.user_departments(organization_id,user_id,department_id) values(p_organization_id,p_user_id,p_department_id);
  insert into hospital.professionals(organization_id,facility_id,department_id,user_id,professional_code,full_name,
    professional_type,specialty,license_number,license_issuer,license_expires_on,employment_type,status,created_by)
  values(p_organization_id,p_facility_id,p_department_id,p_user_id,trim(p_professional_code),trim(p_full_name),
    p_professional_type,p_specialty,p_license_number,p_license_issuer,p_license_expires_on,p_employment_type,'pending',p_actor_user_id)
  returning id into v_professional_id;
  insert into audit.audit_events(organization_id,facility_id,actor_user_id,event_type,action,resource_type,resource_id,purpose,metadata)
  values(p_organization_id,p_facility_id,p_actor_user_id,'professional.invited','create','professional',v_professional_id,
    'Staff onboarding',jsonb_build_object('user_id',p_user_id,'department_id',p_department_id,'role_key',p_role_key));
  return v_professional_id;
end;
$function$;

create or replace function public.hospital_can_invite_professional(
  p_organization_id uuid,p_facility_id uuid,p_department_id uuid,p_actor_user_id uuid,
  p_professional_code text,p_role_key text
) returns boolean
language sql stable security definer
set search_path to 'pg_catalog','core','hospital'
as $function$
  select exists (
    select 1 from core.organization_memberships m
    join core.roles ar on ar.id=m.role_id and ar.organization_id=m.organization_id
    join core.role_permissions rp on rp.role_id=m.role_id
    join core.permissions perm on perm.id=rp.permission_id
    where m.organization_id=p_organization_id and m.user_id=p_actor_user_id
      and m.membership_status='active' and perm.permission_code='professionals.manage'
      and (ar.role_key='group_owner' or (
        exists(select 1 from core.user_facilities uf where uf.organization_id=p_organization_id and uf.user_id=p_actor_user_id and uf.facility_id=p_facility_id)
        and exists(select 1 from core.user_departments ud where ud.organization_id=p_organization_id and ud.user_id=p_actor_user_id and ud.department_id=p_department_id)
      ))
  )
  and exists(select 1 from core.facilities f join core.departments d on d.facility_id=f.id and d.organization_id=f.organization_id
    where f.id=p_facility_id and f.organization_id=p_organization_id and f.status='active' and d.id=p_department_id and d.status='active')
  and exists(select 1 from core.roles r where r.organization_id=p_organization_id and r.role_key=p_role_key and r.status='active'
    and r.role_key<>'group_owner' and (r.role_key<>'hospital_admin' or exists(
      select 1 from core.organization_memberships om join core.roles ownr on ownr.id=om.role_id
      where om.organization_id=p_organization_id and om.user_id=p_actor_user_id and om.membership_status='active' and ownr.role_key='group_owner'
    )))
  and not exists(select 1 from hospital.professionals pr where pr.organization_id=p_organization_id and pr.professional_code=trim(p_professional_code));
$function$;
