
alter table clinical.encounters
  add column if not exists psychology_professional_id uuid;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid='clinical.encounters'::regclass
      and conname='encounters_psychology_professional_org_fk'
  ) then
    alter table clinical.encounters
      add constraint encounters_psychology_professional_org_fk
      foreign key (psychology_professional_id, organization_id)
      references psychology.professionals(id, organization_id)
      on delete restrict;
  end if;
end $$;

create index if not exists encounters_psychology_professional_org_idx
  on clinical.encounters (psychology_professional_id, organization_id)
  where psychology_professional_id is not null;

drop policy if exists clinical_encounters_psychology_read on clinical.encounters;
create policy clinical_encounters_psychology_read
on clinical.encounters
for select to authenticated
using (
  core.has_org_permission(organization_id, 'psychology.clinical.read')
  and psychology.can_access_patient(organization_id, patient_id)
);

create or replace function psychology.check_in_appointment(p_appointment_id uuid)
returns uuid
language plpgsql
security definer
set search_path = pg_catalog, auth, core, psychology, clinical, hospital
as $$
declare
  v_appt psychology.appointments%rowtype;
  v_clinic psychology.clinics%rowtype;
  v_psych_prof psychology.professionals%rowtype;
  v_hospital_professional_id uuid;
  v_encounter_id uuid;
  v_encounter_number text;
  v_independent_clinic boolean;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  select * into v_appt
  from psychology.appointments
  where id = p_appointment_id
  for update;

  if not found then
    raise exception 'Appointment not found' using errcode = 'P0002';
  end if;

  select * into v_clinic
  from psychology.clinics
  where id = v_appt.clinic_id
    and organization_id = v_appt.organization_id
    and status = 'active';

  if not found then
    raise exception 'Clinic is not active' using errcode = '23514';
  end if;

  if v_appt.clinical_encounter_id is not null then
    return v_appt.clinical_encounter_id;
  end if;

  if v_appt.status not in ('scheduled','confirmed','checked_in','in_progress') then
    raise exception 'Appointment status does not allow check-in' using errcode = '23514';
  end if;

  if v_appt.master_patient_id is null or v_appt.professional_id is null then
    raise exception 'A central patient record and assigned professional are required'
      using errcode = '23514';
  end if;

  select * into v_psych_prof
  from psychology.professionals
  where id = v_appt.professional_id
    and organization_id = v_appt.organization_id
    and status = 'active';

  if not found then
    raise exception 'Assigned psychology professional is not active'
      using errcode = '23514';
  end if;

  if not exists (
    select 1 from psychology.professional_clinics pc
    where pc.organization_id = v_appt.organization_id
      and pc.clinic_id = v_appt.clinic_id
      and pc.professional_id = v_appt.professional_id
      and pc.status = 'active'
  ) then
    raise exception 'Professional is not actively assigned to this clinic'
      using errcode = '23514';
  end if;

  v_independent_clinic :=
    v_clinic.facility_id is null and v_clinic.department_id is null;

  if v_independent_clinic then
    if not core.has_org_permission(v_appt.organization_id, 'psychology.schedule.manage')
       or not core.has_org_permission(v_appt.organization_id, 'psychology.clinical.write') then
      raise exception 'Independent-clinic check-in requires psychology schedule and clinical permissions'
        using errcode = '42501';
    end if;

    if not psychology.can_access_patient(v_appt.organization_id, v_appt.master_patient_id) then
      raise exception 'Psychology clinical scope does not allow access to this patient'
        using errcode = '42501';
    end if;

    v_hospital_professional_id := null;
  else
    if not core.has_org_permission(v_appt.organization_id, 'psychology.schedule.manage')
       or not core.has_org_permission(v_appt.organization_id, 'clinical.write') then
      raise exception 'Hospital check-in requires schedule and clinical permissions'
        using errcode = '42501';
    end if;

    if not (
      core.has_org_permission(v_appt.organization_id, 'clinical.scope.override')
      or core.has_facility_department_access(
        v_appt.organization_id, v_appt.facility_id, v_appt.department_id
      )
      or psychology.can_access_patient(v_appt.organization_id, v_appt.master_patient_id)
    ) then
      raise exception 'Hospital clinical scope does not allow access to this patient'
        using errcode = '42501';
    end if;

    select hp.id into v_hospital_professional_id
    from hospital.professionals hp
    where hp.id = v_psych_prof.hospital_professional_id
      and hp.organization_id = v_appt.organization_id
      and hp.status = 'active';

    if v_hospital_professional_id is null then
      raise exception 'Assigned professional is not active in the hospital registry'
        using errcode = '23514';
    end if;
  end if;

  v_encounter_number :=
    'PSY-' ||
    to_char(clock_timestamp() at time zone v_clinic.timezone, 'YYYYMMDD') ||
    '-' ||
    upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8));

  insert into clinical.encounters (
    organization_id, facility_id, department_id, patient_id,
    attending_professional_id, psychology_professional_id,
    encounter_number, encounter_type, status, opened_at,
    created_by, clinic_id
  ) values (
    v_appt.organization_id, v_clinic.facility_id, v_clinic.department_id,
    v_appt.master_patient_id, v_hospital_professional_id,
    case when v_independent_clinic then v_appt.professional_id else null end,
    v_encounter_number, 'outpatient', 'open', now(), auth.uid(), v_appt.clinic_id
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
