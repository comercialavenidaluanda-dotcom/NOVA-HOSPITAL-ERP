
alter table psychology.appointments
  add column if not exists master_patient_id uuid,
  add column if not exists clinical_encounter_id uuid;

create index if not exists appointments_master_patient_schedule_idx
  on psychology.appointments (organization_id, master_patient_id, starts_at)
  where master_patient_id is not null;

create index if not exists appointments_clinical_encounter_idx
  on psychology.appointments (clinical_encounter_id, master_patient_id, organization_id)
  where clinical_encounter_id is not null;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname='appointments_master_patient_org_fk'
      and conrelid='psychology.appointments'::regclass
  ) then
    alter table psychology.appointments
      add constraint appointments_master_patient_org_fk
      foreign key (master_patient_id, organization_id)
      references patient.records(id, organization_id)
      on delete restrict;
  end if;

  if not exists (
    select 1 from pg_constraint
    where conname='appointments_clinical_encounter_patient_fk'
      and conrelid='psychology.appointments'::regclass
  ) then
    alter table psychology.appointments
      add constraint appointments_clinical_encounter_patient_fk
      foreign key (clinical_encounter_id, master_patient_id, organization_id)
      references clinical.encounters(id, patient_id, organization_id)
      on delete restrict;
  end if;
end $$;

create or replace function psychology.sync_appointment_master_patient()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, psychology, patient
as $$
declare
  v_master_patient_id uuid;
begin
  select p.master_patient_id
    into v_master_patient_id
  from psychology.patients p
  where p.id = new.patient_id
    and p.organization_id = new.organization_id;

  if not found then
    raise exception 'Appointment patient does not belong to this organization'
      using errcode = '23503';
  end if;

  if v_master_patient_id is null then
    raise exception 'Patient must be linked to the central patient registry before scheduling'
      using errcode = '23514';
  end if;

  new.master_patient_id := v_master_patient_id;
  return new;
end;
$$;

revoke all on function psychology.sync_appointment_master_patient() from public, anon, authenticated;

drop trigger if exists appointments_sync_master_patient on psychology.appointments;
create trigger appointments_sync_master_patient
before insert or update of patient_id, organization_id, master_patient_id
on psychology.appointments
for each row execute function psychology.sync_appointment_master_patient();

create or replace function psychology.prevent_appointment_overlap()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, psychology
as $$
declare
  v_lock_a bigint;
  v_lock_b bigint;
begin
  if new.status in ('cancelled','no_show') then
    return new;
  end if;

  if new.professional_id is not null then
    v_lock_a := hashtextextended('professional:' || new.professional_id::text, 0);
  else
    v_lock_a := hashtextextended('organization:' || new.organization_id::text, 0);
  end if;
  v_lock_b := hashtextextended('patient:' || new.master_patient_id::text, 0);

  if v_lock_a <= v_lock_b then
    perform pg_advisory_xact_lock(v_lock_a);
    perform pg_advisory_xact_lock(v_lock_b);
  else
    perform pg_advisory_xact_lock(v_lock_b);
    perform pg_advisory_xact_lock(v_lock_a);
  end if;

  if exists (
    select 1
    from psychology.appointments a
    where a.organization_id = new.organization_id
      and a.id is distinct from new.id
      and a.status not in ('cancelled','no_show')
      and tstzrange(a.starts_at, a.ends_at, '[)') &&
          tstzrange(new.starts_at, new.ends_at, '[)')
      and (
        a.master_patient_id = new.master_patient_id
        or (
          new.professional_id is not null
          and a.professional_id = new.professional_id
        )
      )
  ) then
    raise exception 'Appointment overlaps an existing appointment for this patient or professional'
      using errcode = '23P01';
  end if;

  return new;
end;
$$;

revoke all on function psychology.prevent_appointment_overlap() from public, anon, authenticated;

drop trigger if exists appointments_prevent_overlap on psychology.appointments;
create trigger appointments_prevent_overlap
before insert or update of organization_id, patient_id, professional_id, starts_at, ends_at, status
on psychology.appointments
for each row execute function psychology.prevent_appointment_overlap();

comment on column psychology.appointments.master_patient_id is
  'Identificador sincronizado pelo trigger com o registo central patient.records.';
comment on column psychology.appointments.clinical_encounter_id is
  'Episodio clinico central associado apos check-in/inicio da consulta.';
