
create schema if not exists interop;

revoke all on schema interop from public;
revoke all on schema interop from anon;
grant usage on schema interop to authenticated;

insert into core.permissions (permission_code, domain, description)
values (
  'interop.fhir.patient.export',
  'interop',
  'Autoriza a exportação do recurso FHIR R4 Patient dentro do âmbito organizacional permitido.'
)
on conflict (permission_code) do nothing;

create or replace function interop.export_patient_fhir_r4(
  p_organization_id uuid,
  p_patient_id uuid
)
returns jsonb
language plpgsql
stable
security invoker
set search_path = pg_catalog, interop, patient, core, psychology, auth
as $function$
declare
  v_patient patient.records%rowtype;
  v_telecom jsonb := '[]'::jsonb;
  v_name jsonb := '[]'::jsonb;
  v_gender text := 'unknown';
  v_resource jsonb;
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

  select r.*
    into v_patient
  from patient.records r
  where r.id = p_patient_id
    and r.organization_id = p_organization_id
    and r.record_status <> 'merged';

  if not found then
    raise exception 'PATIENT_NOT_FOUND_OR_NOT_ACCESSIBLE' using errcode = 'P0002';
  end if;

  if nullif(btrim(v_patient.full_name), '') is not null then
    v_name := jsonb_build_array(
      jsonb_build_object('use', 'official', 'text', v_patient.full_name)
    );
  end if;

  if nullif(btrim(v_patient.preferred_name), '') is not null
     and v_patient.preferred_name <> v_patient.full_name then
    v_name := v_name || jsonb_build_array(
      jsonb_build_object('use', 'usual', 'text', v_patient.preferred_name)
    );
  end if;

  if nullif(btrim(v_patient.contact_phone), '') is not null then
    v_telecom := v_telecom || jsonb_build_array(
      jsonb_build_object('system', 'phone', 'value', v_patient.contact_phone)
    );
  end if;

  if nullif(btrim(v_patient.contact_email), '') is not null then
    v_telecom := v_telecom || jsonb_build_array(
      jsonb_build_object('system', 'email', 'value', v_patient.contact_email)
    );
  end if;

  v_gender := case lower(coalesce(btrim(v_patient.sex), ''))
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

  v_resource := jsonb_build_object(
    'resourceType', 'Patient',
    'id', v_patient.id::text,
    'meta', jsonb_build_object(
      'versionId', floor(extract(epoch from v_patient.updated_at))::bigint::text,
      'lastUpdated', to_char(
        v_patient.updated_at at time zone 'UTC',
        'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'
      )
    ),
    'identifier', jsonb_build_array(
      jsonb_build_object(
        'use', 'usual',
        'system', 'urn:nova-hospital:identifier:medical-id',
        'value', v_patient.medical_id
      ),
      jsonb_build_object(
        'use', 'usual',
        'system', 'urn:nova-hospital:identifier:patient-number',
        'value', v_patient.patient_number
      )
    ),
    'active', (v_patient.record_status = 'active'),
    'name', v_name,
    'gender', v_gender,
    'telecom', v_telecom
  );

  if v_patient.birth_date is not null then
    v_resource := v_resource || jsonb_build_object(
      'birthDate', to_char(v_patient.birth_date, 'YYYY-MM-DD')
    );
  end if;

  return v_resource;
end;
$function$;

revoke all on function interop.export_patient_fhir_r4(uuid, uuid) from public;
revoke all on function interop.export_patient_fhir_r4(uuid, uuid) from anon;
grant execute on function interop.export_patient_fhir_r4(uuid, uuid) to authenticated;
