create table if not exists hospital.nursing_fluid_balance_entries (
 id uuid primary key default gen_random_uuid(), organization_id uuid not null, facility_id uuid not null, department_id uuid not null, admission_id uuid not null, patient_id uuid not null,
 entry_type text not null check (entry_type in ('intake','output')), fluid_category text not null check (length(btrim(fluid_category)) between 2 and 80),
 constraint nursing_fluid_balance_category_matches_direction check ((entry_type='intake' and fluid_category in ('oral','intravenous','enteral','other')) or (entry_type='output' and fluid_category in ('urine','vomit','drainage','other'))),
 description text, amount_ml numeric(10,2) not null check (amount_ml > 0 and amount_ml <= 100000), occurred_at timestamptz not null,
 recorded_by uuid not null default auth.uid(), created_at timestamptz not null default now(),
 constraint nursing_fluid_balance_description_length check (description is null or length(description) <= 1000)
);
create index if not exists nursing_fluid_balance_admission_time_idx on hospital.nursing_fluid_balance_entries (organization_id, admission_id, occurred_at desc);
alter table hospital.nursing_fluid_balance_entries enable row level security;
alter table hospital.nursing_fluid_balance_entries force row level security;
drop policy if exists nursing_fluid_balance_read_scoped on hospital.nursing_fluid_balance_entries;
create policy nursing_fluid_balance_read_scoped on hospital.nursing_fluid_balance_entries for select to authenticated using (core.has_org_permission(organization_id, 'hospital.nursing.read') and core.has_facility_department_access(organization_id, facility_id, department_id));
drop policy if exists nursing_fluid_balance_insert_scoped on hospital.nursing_fluid_balance_entries;
create policy nursing_fluid_balance_insert_scoped on hospital.nursing_fluid_balance_entries for insert to authenticated with check (
 recorded_by = auth.uid() and core.has_org_permission(organization_id, 'hospital.nursing.write') and core.has_facility_department_access(organization_id, facility_id, department_id)
 and exists (select 1 from hospital.inpatient_admissions a where a.id=nursing_fluid_balance_entries.admission_id and a.organization_id=nursing_fluid_balance_entries.organization_id and a.facility_id=nursing_fluid_balance_entries.facility_id and a.department_id=nursing_fluid_balance_entries.department_id and a.patient_id=nursing_fluid_balance_entries.patient_id and a.status='admitted')
);
grant select, insert on hospital.nursing_fluid_balance_entries to authenticated;
revoke update, delete on hospital.nursing_fluid_balance_entries from anon, authenticated;