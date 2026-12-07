
create or replace function patient.get_patient_administrative_summary(
  p_organization_id uuid,
  p_patient_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, patient, psychology, core
as $function$
declare
  v_result jsonb;
begin
  if auth.uid() is null then
    raise exception 'AUTH_REQUIRED' using errcode = '28000';
  end if;

  if p_organization_id is null or p_patient_id is null
     or not (
       core.has_org_permission(p_organization_id, 'patients.directory.read')
       or core.has_org_permission(p_organization_id, 'patients.directory.manage')
     ) then
    raise exception 'PATIENT_DIRECTORY_FORBIDDEN' using errcode = '42501';
  end if;

  if not exists (
    select 1 from patient.records r
    where r.id = p_patient_id
      and r.organization_id = p_organization_id
      and r.record_status <> 'merged'
  ) then
    raise exception 'PATIENT_NOT_FOUND' using errcode = 'P0002';
  end if;

  select jsonb_build_object(
    'identity', jsonb_build_object(
      'patient_id', r.id,
      'medical_id', r.medical_id,
      'patient_number', r.patient_number,
      'full_name', r.full_name,
      'preferred_name', r.preferred_name,
      'birth_date', r.birth_date,
      'sex', r.sex,
      'preferred_language', r.preferred_language,
      'contact_phone', r.contact_phone,
      'contact_email', r.contact_email,
      'address', r.address,
      'record_status', r.record_status,
      'registered_at', r.created_at
    ),
    'guardians', coalesce((
      select jsonb_agg(jsonb_build_object(
        'guardian_id', g.id,
        'full_name', g.full_name,
        'relationship', gl.relationship_type,
        'is_primary', gl.is_primary,
        'has_legal_authority', gl.has_legal_authority,
        'legal_authority_verified', (
          gl.legal_authority_verified_at is not null
          and gl.legal_authority_verified_by is not null
          and nullif(btrim(gl.legal_authority_evidence_path), '') is not null
        ),
        'may_receive_reports', gl.may_receive_reports,
        'may_book_sessions', gl.may_book_sessions,
        'link_status', gl.status
      ) order by gl.is_primary desc, g.full_name)
      from patient.guardian_patient_links gl
      join patient.guardians g
        on g.id = gl.guardian_id
       and g.organization_id = gl.organization_id
      where gl.organization_id = r.organization_id
        and gl.patient_id = r.id
    ), '[]'::jsonb),
    'consents', coalesce((
      select jsonb_agg(jsonb_build_object(
        'consent_id', gc.id,
        'consent_type', gc.consent_type,
        'status', gc.status,
        'signed_at', gc.signed_at,
        'expires_at', gc.expires_at,
        'recorded_at', gc.created_at
      ) order by gc.created_at desc)
      from patient.guardian_consents gc
      where gc.organization_id = r.organization_id
        and gc.patient_id = r.id
    ), '[]'::jsonb),
    'appointments', coalesce((
      select jsonb_agg(jsonb_build_object(
        'appointment_id', a.id,
        'starts_at', a.starts_at,
        'ends_at', a.ends_at,
        'status', a.status,
        'appointment_kind', a.appointment_kind,
        'clinic_id', a.clinic_id,
        'professional_id', a.professional_id,
        'service_id', a.service_id,
        'created_at', a.created_at
      ) order by a.starts_at desc)
      from psychology.appointments a
      where a.organization_id = r.organization_id
        and a.patient_id = r.id
    ), '[]'::jsonb)
  )
  into v_result
  from patient.records r
  where r.id = p_patient_id
    and r.organization_id = p_organization_id;

  return v_result;
end;
$function$;

create or replace function clinical.get_patient_encounter_history(
  p_organization_id uuid,
  p_patient_id uuid,
  p_limit integer default 50,
  p_offset integer default 0
)
returns table (
  encounter_id uuid,
  encounter_number text,
  encounter_type text,
  encounter_status text,
  opened_at timestamptz,
  closed_at timestamptz,
  clinic_id uuid,
  facility_id uuid,
  department_id uuid,
  attending_professional_id uuid,
  psychology_professional_id uuid
)
language plpgsql
security definer
set search_path = pg_catalog, clinical, psychology, core
as $function$
begin
  if auth.uid() is null then
    raise exception 'AUTH_REQUIRED' using errcode = '28000';
  end if;

  if p_organization_id is null or p_patient_id is null
     or not (
       core.has_org_permission(p_organization_id, 'clinical.read')
       or core.has_org_permission(p_organization_id, 'clinical.supervise')
     )
     or not psychology.can_access_patient(p_organization_id, p_patient_id) then
    raise exception 'CLINICAL_HISTORY_FORBIDDEN' using errcode = '42501';
  end if;

  if p_limit is null or p_limit < 1 or p_limit > 100
     or p_offset is null or p_offset < 0 or p_offset > 10000 then
    raise exception 'INVALID_PAGINATION' using errcode = '22023';
  end if;

  return query
  select e.id, e.encounter_number, e.encounter_type, e.status,
         e.opened_at, e.closed_at, e.clinic_id, e.facility_id,
         e.department_id, e.attending_professional_id,
         e.psychology_professional_id
  from clinical.encounters e
  where e.organization_id = p_organization_id
    and e.patient_id = p_patient_id
  order by e.opened_at desc, e.id
  limit p_limit offset p_offset;
end;
$function$;

revoke all on function patient.get_patient_administrative_summary(uuid, uuid) from public, anon;
revoke all on function clinical.get_patient_encounter_history(uuid, uuid, integer, integer) from public, anon;
grant execute on function patient.get_patient_administrative_summary(uuid, uuid) to authenticated, service_role;
grant execute on function clinical.get_patient_encounter_history(uuid, uuid, integer, integer) to authenticated, service_role;

comment on function patient.get_patient_administrative_summary(uuid, uuid) is
  'Administrative patient card with guardian, consent and appointment history. Excludes clinical notes and encounter details.';
comment on function clinical.get_patient_encounter_history(uuid, uuid, integer, integer) is
  'Permission-gated encounter metadata history. Does not return diagnoses, observations, treatment or clinical notes.';
