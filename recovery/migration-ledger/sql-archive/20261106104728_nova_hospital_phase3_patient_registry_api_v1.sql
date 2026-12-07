
create or replace function public.nova_patient_registry_search(
  p_user_id uuid,
  p_organization_id uuid,
  p_query text
) returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, core, patient
as $$
declare
  v_results jsonb;
begin
  if p_user_id is null or p_organization_id is null
     or nullif(btrim(p_query), '') is null
     or length(btrim(p_query)) < 2
     or length(btrim(p_query)) > 100 then
    raise exception 'INVALID_SEARCH' using errcode = '22023';
  end if;

  if not exists (
    select 1
    from core.organization_memberships m
    join core.user_profiles up on up.user_id = m.user_id and up.status = 'active'
    join core.role_permissions rp on rp.role_id = m.role_id
    join core.permissions perm on perm.id = rp.permission_id
    where m.organization_id = p_organization_id
      and m.user_id = p_user_id
      and m.membership_status = 'active'
      and perm.permission_code = 'patients.directory.read'
  ) then
    raise exception 'NOT_AUTHORIZED' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(to_jsonb(x) order by x.full_name), '[]'::jsonb)
  into v_results
  from (
    select r.id, r.patient_number, r.full_name, r.preferred_name,
           r.birth_date, r.record_status
    from patient.records r
    where r.organization_id = p_organization_id
      and r.record_status <> 'merged'
      and (
        r.full_name ilike '%' || replace(replace(replace(btrim(p_query), '\\', '\\\\'), '%', '\\%'), '_', '\\_') || '%'
        or r.patient_number ilike '%' || replace(replace(replace(btrim(p_query), '\\', '\\\\'), '%', '\\%'), '_', '\\_') || '%'
      )
    order by r.full_name
    limit 20
  ) x;

  return jsonb_build_object('success', true, 'results', v_results, 'limit', 20);
end;
$$;

create or replace function public.nova_patient_registry_register(
  p_user_id uuid,
  p_organization_id uuid,
  p_full_name text,
  p_preferred_name text default null,
  p_birth_date date default null,
  p_sex text default null,
  p_preferred_language text default 'pt-AO',
  p_contact_phone text default null,
  p_contact_email text default null
) returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, core, patient
as $$
declare
  v_duplicate jsonb;
  v_id uuid;
  v_number text;
  v_age_group text;
  v_row jsonb;
begin
  if p_user_id is null or p_organization_id is null
     or nullif(btrim(p_full_name), '') is null
     or length(btrim(p_full_name)) > 180
     or (p_preferred_name is not null and length(p_preferred_name) > 100)
     or (p_contact_phone is not null and length(p_contact_phone) > 40)
     or (p_contact_email is not null and length(p_contact_email) > 254)
     or (p_sex is not null and p_sex not in ('male','female','other','undisclosed'))
     or (p_birth_date is not null and p_birth_date > current_date)
     or (p_preferred_language is not null and length(p_preferred_language) > 20) then
    raise exception 'INVALID_PATIENT_DATA' using errcode = '22023';
  end if;

  if not exists (
    select 1
    from core.organization_memberships m
    join core.user_profiles up on up.user_id = m.user_id and up.status = 'active'
    join core.role_permissions rp on rp.role_id = m.role_id
    join core.permissions perm on perm.id = rp.permission_id
    where m.organization_id = p_organization_id
      and m.user_id = p_user_id
      and m.membership_status = 'active'
      and perm.permission_code = 'patients.directory.register'
  ) or not exists (
    select 1
    from core.organization_memberships m
    join core.user_profiles up on up.user_id = m.user_id and up.status = 'active'
    join core.role_permissions rp on rp.role_id = m.role_id
    join core.permissions perm on perm.id = rp.permission_id
    where m.organization_id = p_organization_id
      and m.user_id = p_user_id
      and m.membership_status = 'active'
      and perm.permission_code = 'patients.directory.read'
  ) then
    raise exception 'NOT_AUTHORIZED' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(to_jsonb(d)), '[]'::jsonb)
  into v_duplicate
  from (
    select r.id, r.patient_number, r.full_name, r.birth_date
    from patient.records r
    where r.organization_id = p_organization_id
      and r.record_status <> 'merged'
      and lower(btrim(r.full_name)) = lower(btrim(p_full_name))
      and (
        (p_birth_date is not null and r.birth_date = p_birth_date)
        or (p_birth_date is null and nullif(btrim(p_contact_phone), '') is not null
            and regexp_replace(coalesce(r.contact_phone,''), '\\D', '', 'g') =
                regexp_replace(btrim(p_contact_phone), '\\D', '', 'g'))
        or (p_birth_date is null and nullif(btrim(p_contact_phone), '') is null)
      )
    order by r.created_at desc
    limit 10
  ) d;

  if jsonb_array_length(v_duplicate) > 0 then
    return jsonb_build_object(
      'success', false,
      'status', 'duplicate_review_required',
      'message', 'Foram encontrados possíveis registos existentes. Revise antes de criar outro paciente.',
      'possible_duplicates', v_duplicate
    );
  end if;

  v_id := gen_random_uuid();
  v_number := 'NOVA-' || to_char(current_date, 'YYYYMMDD') || '-' ||
              upper(substr(replace(v_id::text, '-', ''), 1, 8));
  v_age_group := case
    when p_birth_date is null then 'unknown'
    when p_birth_date > (current_date - interval '18 years')::date then 'minor'
    else 'adult'
  end;

  insert into patient.records (
    id, organization_id, patient_number, full_name, preferred_name,
    birth_date, sex, preferred_language, contact_phone, contact_email,
    record_status, registration_source, created_by
  ) values (
    v_id, p_organization_id, v_number, btrim(p_full_name),
    nullif(btrim(p_preferred_name), ''), p_birth_date, p_sex,
    coalesce(nullif(btrim(p_preferred_language), ''), 'pt-AO'),
    nullif(btrim(p_contact_phone), ''), nullif(lower(btrim(p_contact_email)), ''),
    'active', 'manual', p_user_id
  );

  select jsonb_build_object(
    'id', r.id, 'patient_number', r.patient_number,
    'full_name', r.full_name, 'preferred_name', r.preferred_name,
    'birth_date', r.birth_date, 'record_status', r.record_status,
    'age_group', v_age_group, 'created_at', r.created_at
  ) into v_row
  from patient.records r where r.id = v_id;

  return jsonb_build_object('success', true, 'status', 'created', 'patient', v_row);
end;
$$;

revoke all on function public.nova_patient_registry_search(uuid,uuid,text) from public, anon, authenticated;
revoke all on function public.nova_patient_registry_register(uuid,uuid,text,text,date,text,text,text,text) from public, anon, authenticated;
grant execute on function public.nova_patient_registry_search(uuid,uuid,text) to service_role;
grant execute on function public.nova_patient_registry_register(uuid,uuid,text,text,date,text,text,text,text) to service_role;
