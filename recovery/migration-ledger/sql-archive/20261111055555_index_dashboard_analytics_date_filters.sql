
create index if not exists patient_records_org_created_luanda_day_idx
  on patient.records (organization_id, (((created_at at time zone 'Africa/Luanda'))::date));
create index if not exists clinical_encounters_org_opened_luanda_day_idx
  on clinical.encounters (organization_id, (((opened_at at time zone 'Africa/Luanda'))::date));
create index if not exists reception_visits_org_arrived_luanda_day_idx
  on patient.reception_visits (organization_id, (((arrived_at at time zone 'Africa/Luanda'))::date))
  where arrived_at is not null;
create index if not exists psychology_appointments_org_starts_luanda_day_idx
  on psychology.appointments (organization_id, (((starts_at at time zone 'Africa/Luanda'))::date));
create index if not exists inpatient_admissions_org_admitted_luanda_day_idx
  on hospital.inpatient_admissions (organization_id, (((admitted_at at time zone 'Africa/Luanda'))::date));
