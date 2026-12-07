
alter table patient.records
  add column if not exists medical_id text;

alter table patient.records
  alter column medical_id set default ('NID-' || upper(replace(gen_random_uuid()::text, '-', '')));

update patient.records
set medical_id = ('NID-' || upper(replace(gen_random_uuid()::text, '-', '')))
where medical_id is null or btrim(medical_id) = '';

alter table patient.records
  alter column medical_id set not null;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'patient.records'::regclass
      and conname = 'patient_records_medical_id_format_ck'
  ) then
    alter table patient.records
      add constraint patient_records_medical_id_format_ck
      check (medical_id ~ '^NID-[A-F0-9]{32}$') not valid;
  end if;
end $$;

alter table patient.records
  validate constraint patient_records_medical_id_format_ck;

create unique index if not exists patient_records_org_medical_id_uq
  on patient.records (organization_id, medical_id);

create index if not exists patient_records_org_phone_search_idx
  on patient.records (organization_id, contact_phone);

create or replace function patient.search_patient_directory(
  p_organization_id uuid,
  p_query text,
  p_limit integer default 20,
  p_offset integer default 0
)
returns table (
  patient_id uuid,
  medical_id text,
  patient_number text,
  full_name text,
  preferred_name text,
  birth_date date,
  contact_phone text,
  record_status text,
  registered_at timestamptz,
  guardian_authority_pending boolean,
  clinical_care_consent_pending boolean
)
language plpgsql
security definer
set search_path = pg_catalog, patient, core
as $function$
declare
  v_query text;
  v_digits text;
begin
  if auth.uid() is null then
    raise exception 'AUTH_REQUIRED' using errcode = '28000';
  end if;

  if p_organization_id is null
     or not (
       core.has_org_permission(p_organization_id, 'patients.directory.read')
       or core.has_org_permission(p_organization_id, 'patients.directory.manage')
     ) then
    raise exception 'PATIENT_DIRECTORY_FORBIDDEN' using errcode = '42501';
  end if;

  v_query := lower(btrim(coalesce(p_query, '')));
  v_digits := regexp_replace(coalesce(p_query, ''), '[^0-9]', '', 'g');

  if length(v_query) < 2 and length(v_digits) < 4 then
    raise exception 'SEARCH_QUERY_TOO_SHORT' using errcode = '22023';
  end if;

  if p_limit is null or p_limit < 1 or p_limit > 50 then
    raise exception 'INVALID_PAGE_SIZE' using errcode = '22023';
  end if;

  if p_offset is null or p_offset < 0 or p_offset > 10000 then
    raise exception 'INVALID_PAGE_OFFSET' using errcode = '22023';
  end if;

  return query
  select
    r.id,
    r.medical_id,
    r.patient_number,
    r.full_name,
    r.preferred_name,
    r.birth_date,
    r.contact_phone,
    r.record_status,
    r.created_at,
    (
      r.birth_date is not null
      and r.birth_date > (current_date - interval '18 years')::date
      and (
        not exists (
          select 1
          from patient.guardian_patient_links gl
          where gl.organization_id = r.organization_id
            and gl.patient_id = r.id
            and gl.status = 'active'
            and gl.has_legal_authority = true
            and gl.legal_authority_verified_at is not null
            and gl.legal_authority_verified_by is not null
            and nullif(btrim(gl.legal_authority_evidence_path), '') is not null
        )
      )
    ) as guardian_authority_pending,
    (
      r.birth_date is not null
      and r.birth_date > (current_date - interval '18 years')::date
      and exists (
        select 1
        from patient.guardian_consents gc
        where gc.organization_id = r.organization_id
          and gc.patient_id = r.id
          and gc.consent_type = 'clinical_care_minor'
          and gc.status in ('pending', 'denied', 'withdrawn', 'expired')
          and (gc.expires_at is null or gc.expires_at > now())
      )
    ) as clinical_care_consent_pending
  from patient.records r
  where r.organization_id = p_organization_id
    and r.record_status <> 'merged'
    and (
      position(v_query in lower(r.full_name)) > 0
      or position(v_query in lower(coalesce(r.preferred_name, ''))) > 0
      or position(v_query in lower(r.patient_number)) > 0
      or position(v_query in lower(r.medical_id)) > 0
      or (
        length(v_digits) >= 4
        and position(v_digits in regexp_replace(coalesce(r.contact_phone, ''), '[^0-9]', '', 'g')) > 0
      )
    )
  order by
    case when lower(r.patient_number) = v_query then 0
         when lower(r.medical_id) = v_query then 1
         when lower(r.full_name) = v_query then 2
         else 3 end,
    r.full_name,
    r.id
  limit p_limit
  offset p_offset;
end;
$function$;

revoke all on function patient.search_patient_directory(uuid, text, integer, integer) from public, anon;
grant execute on function patient.search_patient_directory(uuid, text, integer, integer) to authenticated, service_role;

comment on column patient.records.medical_id is
  'Opaque NOVA patient identity code. It is not an authentication token and grants no access by itself.';

comment on function patient.search_patient_directory(uuid, text, integer, integer) is
  'Organization-scoped patient directory search. Returns minimal identity data and safeguarding flags; never returns clinical notes.';
