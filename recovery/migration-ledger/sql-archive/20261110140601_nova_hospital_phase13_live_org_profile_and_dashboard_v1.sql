
create or replace function core.get_organization_profile(p_organization_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_org core.organizations%rowtype;
  v_reg core.organization_registration_profiles%rowtype;
  v_has_reg boolean := false;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not core.has_org_permission(p_organization_id, 'org.manage') then
    raise exception 'Insufficient permission to view organization profile';
  end if;
  select * into v_org from core.organizations where id = p_organization_id;
  if not found then raise exception 'Organization not found'; end if;
  select * into v_reg from core.organization_registration_profiles
   where organization_id = p_organization_id;
  v_has_reg := found;
  return jsonb_build_object(
    'organization_id', v_org.id,
    'legal_name', v_org.legal_name,
    'display_name', v_org.display_name,
    'slug', v_org.slug,
    'country_code', v_org.country_code,
    'default_currency', v_org.default_currency,
    'default_locale', v_org.default_locale,
    'default_timezone', v_org.default_timezone,
    'organization_status', v_org.status,
    'has_registration_profile', v_has_reg,
    'tax_identifier', case when v_has_reg then v_reg.tax_identifier else null end,
    'commercial_registration_number', case when v_has_reg then v_reg.commercial_registration_number else null end,
    'contact_email', case when v_has_reg then v_reg.contact_email else null end,
    'contact_phone', case when v_has_reg then v_reg.contact_phone else null end,
    'address_line', case when v_has_reg then v_reg.address_line else null end,
    'city', case when v_has_reg then v_reg.city else null end,
    'province', case when v_has_reg then v_reg.province else null end,
    'website', case when v_has_reg then v_reg.website else null end,
    'administrator_full_name', case when v_has_reg then v_reg.administrator_full_name else null end,
    'administrator_job_title', case when v_has_reg then v_reg.administrator_job_title else null end,
    'registration_status', case when v_has_reg then v_reg.registration_status else 'incomplete' end,
    'updated_at', v_org.updated_at
  );
end;
$function$;

create or replace function core.update_organization_profile(
  p_organization_id uuid,
  p_profile jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user_id uuid := auth.uid();
  v_legal_name text;
  v_display_name text;
  v_slug text;
  v_tax_identifier text;
  v_contact_email text;
  v_contact_phone text;
  v_address_line text;
  v_city text;
  v_province text;
  v_website text;
  v_admin_name text;
  v_admin_title text;
  v_status text;
begin
  if v_user_id is null then raise exception 'Authentication required'; end if;
  if not core.has_org_permission(p_organization_id, 'org.manage') then
    raise exception 'Insufficient permission to update organization profile';
  end if;
  if p_profile is null or jsonb_typeof(p_profile) <> 'object' then
    raise exception 'Invalid organization profile payload';
  end if;

  v_legal_name := nullif(btrim(p_profile->>'legal_name'), '');
  v_display_name := nullif(btrim(p_profile->>'display_name'), '');
  v_slug := lower(nullif(btrim(p_profile->>'slug'), ''));
  v_tax_identifier := nullif(upper(btrim(p_profile->>'tax_identifier')), '');
  v_contact_email := lower(nullif(btrim(p_profile->>'contact_email'), ''));
  v_contact_phone := nullif(btrim(p_profile->>'contact_phone'), '');
  v_address_line := nullif(btrim(p_profile->>'address_line'), '');
  v_city := nullif(btrim(p_profile->>'city'), '');
  v_province := nullif(btrim(p_profile->>'province'), '');
  v_website := nullif(btrim(p_profile->>'website'), '');
  v_admin_name := nullif(btrim(p_profile->>'administrator_full_name'), '');
  v_admin_title := nullif(btrim(p_profile->>'administrator_job_title'), '');

  if v_legal_name is null or v_display_name is null or v_slug is null
     or v_tax_identifier is null or v_contact_email is null or v_contact_phone is null
     or v_address_line is null or v_city is null or v_admin_name is null then
    raise exception 'Preencha a denominação legal, nome comercial, slug, NIF, email, telefone, morada, cidade e administrador';
  end if;
  if length(v_legal_name) > 200 or length(v_display_name) > 120
     or length(v_slug) < 3 or length(v_slug) > 80
     or length(v_tax_identifier) > 40 or length(v_contact_phone) > 40
     or length(v_address_line) > 300 or length(v_admin_name) > 160 then
    raise exception 'Um ou mais campos excedem o limite permitido';
  end if;
  if v_slug !~ '^[a-z0-9]+(-[a-z0-9]+)*$' then
    raise exception 'Identificador inválido. Use apenas letras minúsculas, números e hífen';
  end if;
  if v_contact_email !~* '^[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}$' then
    raise exception 'Email institucional inválido';
  end if;
  if v_website is not null and v_website !~* '^https?://' then
    raise exception 'O website deve começar por http:// ou https://';
  end if;
  if exists (select 1 from core.organizations o where o.slug = v_slug and o.id <> p_organization_id) then
    raise exception 'Este identificador institucional já está em utilização';
  end if;
  if exists (
    select 1 from core.organization_registration_profiles r
    where upper(btrim(r.tax_identifier)) = v_tax_identifier
      and r.organization_id <> p_organization_id
  ) then
    raise exception 'Já existe uma instituição registada com este NIF';
  end if;

  update core.organizations
     set legal_name = v_legal_name,
         display_name = v_display_name,
         slug = v_slug,
         updated_at = now()
   where id = p_organization_id;

  insert into core.organization_registration_profiles (
    organization_id, tax_identifier, commercial_registration_number,
    contact_email, contact_phone, address_line, city, province, website,
    administrator_full_name, administrator_job_title, registration_status,
    updated_at
  ) values (
    p_organization_id, v_tax_identifier,
    nullif(btrim(p_profile->>'commercial_registration_number'), ''),
    v_contact_email, v_contact_phone, v_address_line, v_city, v_province, v_website,
    v_admin_name, v_admin_title, 'submitted', now()
  )
  on conflict (organization_id) do update set
    tax_identifier = excluded.tax_identifier,
    commercial_registration_number = excluded.commercial_registration_number,
    contact_email = excluded.contact_email,
    contact_phone = excluded.contact_phone,
    address_line = excluded.address_line,
    city = excluded.city,
    province = excluded.province,
    website = excluded.website,
    administrator_full_name = excluded.administrator_full_name,
    administrator_job_title = excluded.administrator_job_title,
    registration_status = case
      when core.organization_registration_profiles.registration_status = 'verified'
       then 'submitted'
      else core.organization_registration_profiles.registration_status
    end,
    reviewed_at = null,
    reviewed_by = null,
    updated_at = now();

  select registration_status into v_status
    from core.organization_registration_profiles
   where organization_id = p_organization_id;

  return core.get_organization_profile(p_organization_id);
end;
$function$;

create or replace function core.get_organization_dashboard_summary(p_organization_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_result jsonb;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not (
    core.has_org_permission(p_organization_id, 'org.manage')
    or core.has_org_permission(p_organization_id, 'organization.capacity.read')
  ) then
    raise exception 'Insufficient permission to view organization dashboard';
  end if;
  if not exists (select 1 from core.organizations where id = p_organization_id and status = 'active') then
    raise exception 'Organization not found or inactive';
  end if;

  select jsonb_build_object(
    'organization_id', p_organization_id,
    'patients', (select count(*) from patient.records where organization_id = p_organization_id),
    'encounters', (select count(*) from clinical.encounters where organization_id = p_organization_id),
    'professionals', (select count(*) from hospital.professionals where organization_id = p_organization_id),
    'wards', (select count(*) from hospital.wards where organization_id = p_organization_id),
    'rooms', (select count(*) from hospital.rooms where organization_id = p_organization_id),
    'beds', (select count(*) from hospital.beds where organization_id = p_organization_id),
    'active_admissions', (select count(*) from hospital.inpatient_admissions where organization_id = p_organization_id and status = 'admitted'),
    'reception_visits_today', (select count(*) from patient.reception_visits where organization_id = p_organization_id and created_at >= date_trunc('day', now() at time zone 'Africa/Luanda') at time zone 'Africa/Luanda'),
    'appointments', (select count(*) from psychology.appointments where organization_id = p_organization_id),
    'capacity_profile_configured', exists (select 1 from core.organization_capacity_profiles where organization_id = p_organization_id),
    'capacity_onboarding_completed', coalesce((select onboarding_completed from core.organization_capacity_profiles where organization_id = p_organization_id), false),
    'generated_at', now()
  ) into v_result;
  return v_result;
end;
$function$;

create or replace function public.get_organization_profile(p_organization_id uuid)
returns jsonb language sql set search_path = ''
as $function$ select core.get_organization_profile(p_organization_id); $function$;

create or replace function public.update_organization_profile(p_organization_id uuid, p_profile jsonb)
returns jsonb language sql set search_path = ''
as $function$ select core.update_organization_profile(p_organization_id, p_profile); $function$;

create or replace function public.get_organization_dashboard_summary(p_organization_id uuid)
returns jsonb language sql set search_path = ''
as $function$ select core.get_organization_dashboard_summary(p_organization_id); $function$;

revoke all on function core.get_organization_profile(uuid) from public, anon;
revoke all on function core.update_organization_profile(uuid, jsonb) from public, anon;
revoke all on function core.get_organization_dashboard_summary(uuid) from public, anon;
grant execute on function core.get_organization_profile(uuid) to authenticated;
grant execute on function core.update_organization_profile(uuid, jsonb) to authenticated;
grant execute on function core.get_organization_dashboard_summary(uuid) to authenticated;

revoke all on function public.get_organization_profile(uuid) from public, anon;
revoke all on function public.update_organization_profile(uuid, jsonb) from public, anon;
revoke all on function public.get_organization_dashboard_summary(uuid) from public, anon;
grant execute on function public.get_organization_profile(uuid) to authenticated;
grant execute on function public.update_organization_profile(uuid, jsonb) to authenticated;
grant execute on function public.get_organization_dashboard_summary(uuid) to authenticated;
