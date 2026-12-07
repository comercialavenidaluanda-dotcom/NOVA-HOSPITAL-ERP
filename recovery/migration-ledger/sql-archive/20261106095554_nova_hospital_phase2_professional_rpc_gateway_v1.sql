
create or replace function public.hospital_provision_professional(
  p_organization_id uuid,
  p_facility_id uuid,
  p_department_id uuid,
  p_user_id uuid,
  p_actor_user_id uuid,
  p_professional_code text,
  p_full_name text,
  p_professional_type text,
  p_role_key text,
  p_specialty text default null,
  p_license_number text default null,
  p_license_issuer text default null,
  p_license_expires_on date default null,
  p_employment_type text default 'employee'
) returns uuid
language sql
security definer
set search_path to 'pg_catalog','api'
as $function$
  select api.provision_professional(
    p_organization_id,p_facility_id,p_department_id,p_user_id,p_actor_user_id,
    p_professional_code,p_full_name,p_professional_type,p_role_key,p_specialty,
    p_license_number,p_license_issuer,p_license_expires_on,p_employment_type
  );
$function$;

revoke all on function public.hospital_provision_professional(uuid,uuid,uuid,uuid,uuid,text,text,text,text,text,text,text,date,text) from public,anon,authenticated;
grant execute on function public.hospital_provision_professional(uuid,uuid,uuid,uuid,uuid,text,text,text,text,text,text,text,date,text) to service_role;
