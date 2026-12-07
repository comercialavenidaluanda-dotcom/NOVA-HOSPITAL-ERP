
create or replace function interop.export_patient_fhir_r4(
  p_organization_id uuid,
  p_patient_id uuid
)
returns jsonb
language plpgsql
security invoker
set search_path = pg_catalog, interop, patient, core, psychology, auth, extensions
as $function$
declare
  v_summary jsonb;
  v_identity jsonb;
  v_telecom jsonb := '[]'::jsonb;
  v_name jsonb := '[]'::jsonb;
  v_gender text := 'unknown';
  v_resource jsonb;
  v_registered_at timestamptz;
  v_fhir_id text;
begin
  if auth.uid() is null then
    raise exception 'AUTH_REQUIRED' using errcode = '28000';
  end if;

  if not core.has_org_permission(p_organization_id, 'interop.fhir.patient.export') then
    raise exception 'FHIR_EXPORT_FORBIDDEN' using errcode = '42501';
  end if;

  if not (
    core.has_org_permission(p_organization_id, 'patients.directory.read')
    or core.has_org_permission(p_organization_id, 'patients.directory.manage')
  ) then
    raise exception 'PATIENT_DIRECTORY_ACCESS_REQUIRED' using errcode = '42501';
  end if;

  if not psychology.can_access_patient(p_organization_id, p_patient_id) then
    raise exception 'PATIENT_ACCESS_FORBIDDEN' using errcode = '42501';
  end if;

  v_summary := patient.get_patient_administrative_summary(
    p_organization_id,
    p_patient_id
  );
  v_identity := v_summary -> 'identity';

  if v_identity is null or v_identity = 'null'::jsonb then
    raise exception 'PATIENT_NOT_FOUND_OR_NOT_ACCESSIBLE' using errcode = 'P0002';
  end if;

  -- Stable, organization-scoped pseudonymous FHIR id; never emit the internal UUID.
  v_fhir_id := encode(
    extensions.digest(
      convert_to(
        'nova-hospital:fhir-r4:patient:' || p_organization_id::text || ':' ||
        (v_identity ->> 'patient_id'),
        'UTF8'
      ),
      'sha256'
    ),
    'hex'
  );

  if nullif(btrim(v_identity ->> 'full_name'), '') is not null then
    v_name := jsonb_build_array(
      jsonb_build_object('use', 'official', 'text', v_identity ->> 'full_name')
    );
  end if;

  if nullif(btrim(v_identity ->> 'preferred_name'), '') is not null
     and v_identity ->> 'preferred_name' <> v_identity ->> 'full_name' then
    v_name := v_name || jsonb_build_array(
      jsonb_build_object('use', 'usual', 'text', v_identity ->> 'preferred_name')
    );
  end if;

  if nullif(btrim(v_identity ->> 'contact_phone'), '') is not null then
    v_telecom := v_telecom || jsonb_build_array(
      jsonb_build_object('system', 'phone', 'value', v_identity ->> 'contact_phone')
    );
  end if;

  if nullif(btrim(v_identity ->> 'contact_email'), '') is not null then
    v_telecom := v_telecom || jsonb_build_array(
      jsonb_build_object('system', 'email', 'value', v_identity ->> 'contact_email')
    );
  end if;

  v_gender := case lower(coalesce(btrim(v_identity ->> 'sex'), ''))
    when 'male' then 'male'
    when 'm' then 'male'
    when 'masculino' then 'male'
    when 'female' then 'female'
    when 'f' then 'female'
    when 'feminino' then 'female'
    when 'other' then 'other'
    when 'outro' then 'other'
    else 'unknown'
  end;

  v_registered_at := nullif(v_identity ->> 'registered_at', '')::timestamptz;

  v_resource := jsonb_build_object(
    'resourceType', 'Patient',
    'id', v_fhir_id,
    'meta', jsonb_build_object(
      'versionId', '1',
      'lastUpdated', case
        when v_registered_at is not null then
          to_char(v_registered_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"')
        else null
      end
    ),
    'identifier', jsonb_build_array(
      jsonb_build_object(
        'use', 'usual',
        'system', 'urn:nova-hospital:identifier:medical-id',
        'value', v_identity ->> 'medical_id'
      ),
      jsonb_build_object(
        'use', 'usual',
        'system', 'urn:nova-hospital:identifier:patient-number',
        'value', v_identity ->> 'patient_number'
      )
    ),
    'active', (v_identity ->> 'record_status' = 'active'),
    'name', v_name,
    'gender', v_gender,
    'telecom', v_telecom
  );

  if nullif(v_identity ->> 'birth_date', '') is not null then
    v_resource := v_resource || jsonb_build_object(
      'birthDate', v_identity ->> 'birth_date'
    );
  end if;

  return v_resource;
end;
$function$;

revoke all on function interop.export_patient_fhir_r4(uuid, uuid) from public;
revoke all on function interop.export_patient_fhir_r4(uuid, uuid) from anon;
grant execute on function interop.export_patient_fhir_r4(uuid, uuid) to authenticated;
