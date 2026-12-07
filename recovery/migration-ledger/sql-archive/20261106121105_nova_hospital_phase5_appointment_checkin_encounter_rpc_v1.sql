
create unique index if not exists appointments_clinical_encounter_uq
  on psychology.appointments (clinical_encounter_id)
  where clinical_encounter_id is not null;

create or replace function psychology.check_in_appointment(p_appointment_id uuid)
returns uuid
language plpgsql
security definer
set search_path = pg_catalog, auth, core, psychology, clinical, hospital
as $$
declare
  v_appt psychology.appointments%rowtype;
  v_encounter_id uuid;
  v_hospital_professional_id uuid;
  v_encounter_number text;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  select *
    into v_appt
  from psychology.appointments
  where id = p_appointment_id
  for update;

  if not found then
    raise exception 'Appointment not found' using errcode = 'P0002';
  end if;

  if not core.has_org_permission(v_appt.organization_id, 'psychology.schedule.manage')
     or not core.has_org_permission(v_appt.organization_id, 'clinical.write') then
    raise exception 'Insufficient permissions to check in and open a clinical encounter'
      using errcode = '42501';
  end if;

  if not (
    core.has_org_permission(v_appt.organization_id, 'clinical.scope.override')
    or core.has_facility_department_access(
      v_appt.organization_id, v_appt.facility_id, v_appt.department_id
    )
    or psychology.can_access_patient(v_appt.organization_id, v_appt.patient_id)
  ) then
    raise exception 'Clinical scope does not allow access to this patient'
      using errcode = '42501';
  end if;

  if v_appt.clinical_encounter_id is not null then
    return v_appt.clinical_encounter_id;
  end if;

  if v_appt.status not in ('scheduled','confirmed','checked_in','in_progress') then
    raise exception 'Appointment status does not allow check-in'
      using errcode = '23514';
  end if;

  if v_appt.master_patient_id is null then
    raise exception 'Appointment patient is not linked to the central patient registry'
      using errcode = '23514';
  end if;

  if v_appt.professional_id is null then
    raise exception 'An approved professional must be assigned before check-in'
      using errcode = '23514';
  end if;

  select hp.id
    into v_hospital_professional_id
  from psychology.professionals pp
  join hospital.professionals hp
    on hp.id = pp.hospital_professional_id
   and hp.organization_id = pp.organization_id
  where pp.id = v_appt.professional_id
    and pp.organization_id = v_appt.organization_id
    and pp.status = 'active'
    and hp.status = 'active';

  if v_hospital_professional_id is null then
    raise exception 'Assigned professional is not approved and active in the hospital registry'
      using errcode = '23514';
  end if;

  v_encounter_number :=
    'PSY-' ||
    to_char(clock_timestamp() at time zone 'Africa/Luanda', 'YYYYMMDD') ||
    '-' ||
    upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8));

  insert into clinical.encounters (
    organization_id, facility_id, department_id, patient_id,
    attending_professional_id, encounter_number, encounter_type,
    status, opened_at, created_by, clinic_id
  ) values (
    v_appt.organization_id, v_appt.facility_id, v_appt.department_id,
    v_appt.master_patient_id, v_hospital_professional_id,
    v_encounter_number, 'outpatient', 'open', now(), auth.uid(),
    v_appt.clinic_id
  )
  returning id into v_encounter_id;

  update psychology.appointments
  set status = 'checked_in',
      clinical_encounter_id = v_encounter_id,
      updated_at = now()
  where id = v_appt.id;

  return v_encounter_id;
end;
$$;

revoke all on function psychology.check_in_appointment(uuid) from public, anon;
grant execute on function psychology.check_in_appointment(uuid) to authenticated;

comment on function psychology.check_in_appointment(uuid) is
  'Check-in seguro: valida permissões e escopo, abre episódio central e liga a marcação ao episódio.';
