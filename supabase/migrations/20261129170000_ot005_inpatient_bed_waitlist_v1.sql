-- OT-005: lista de espera de camas hospitalares
-- Incremental e reversível: não altera admissões, camas ou movimentos existentes.
create table if not exists hospital.inpatient_bed_waitlist (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id),
  facility_id uuid not null,
  department_id uuid not null,
  patient_id uuid not null,
  requested_ward_id uuid,
  requested_bed_type text,
  priority text not null default 'normal',
  status text not null default 'waiting',
  clinical_reason text not null,
  notes text,
  requested_at timestamptz not null default now(),
  resolved_at timestamptz,
  created_by uuid not null references auth.users(id),
  resolved_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint inpatient_waitlist_facility_fk foreign key (facility_id, organization_id)
    references core.facilities(id, organization_id),
  constraint inpatient_waitlist_department_fk foreign key (department_id, organization_id)
    references core.departments(id, organization_id),
  constraint inpatient_waitlist_patient_fk foreign key (patient_id, organization_id)
    references patient.records(id, organization_id),
  constraint inpatient_waitlist_ward_fk foreign key (requested_ward_id, organization_id, facility_id, department_id)
    references hospital.wards(id, organization_id, facility_id, department_id),
  constraint inpatient_waitlist_bed_type_check check (
    requested_bed_type is null or requested_bed_type in ('standard','electric','pediatric','maternity','icu','bariatric','isolation','other')
  ),
  constraint inpatient_waitlist_priority_check check (priority in ('normal','urgent','critical')),
  constraint inpatient_waitlist_status_check check (status in ('waiting','cancelled','fulfilled')),
  constraint inpatient_waitlist_reason_check check (length(btrim(clinical_reason)) between 3 and 2000),
  constraint inpatient_waitlist_resolution_check check (
    (status = 'waiting' and resolved_at is null and resolved_by is null)
    or (status in ('cancelled','fulfilled') and resolved_at is not null and resolved_by is not null)
  )
);
create index if not exists inpatient_bed_waitlist_scope_status_time_idx
  on hospital.inpatient_bed_waitlist (organization_id, facility_id, department_id, status, priority, requested_at);
create unique index if not exists inpatient_bed_waitlist_one_open_per_patient_idx
  on hospital.inpatient_bed_waitlist (organization_id, patient_id)
  where status = 'waiting';
alter table hospital.inpatient_bed_waitlist enable row level security;
alter table hospital.inpatient_bed_waitlist force row level security;
drop policy if exists inpatient_bed_waitlist_read on hospital.inpatient_bed_waitlist;
create policy inpatient_bed_waitlist_read on hospital.inpatient_bed_waitlist
for select to authenticated
using (
  core.has_org_permission(organization_id, 'hospital.inpatient.read')
  and core.has_facility_department_access(organization_id, facility_id, department_id)
);
drop policy if exists inpatient_bed_waitlist_insert on hospital.inpatient_bed_waitlist;
create policy inpatient_bed_waitlist_insert on hospital.inpatient_bed_waitlist
for insert to authenticated
with check (
  created_by = (select auth.uid())
  and status = 'waiting'
  and core.has_org_permission(organization_id, 'hospital.beds.manage')
  and core.has_facility_department_access(organization_id, facility_id, department_id)
);
drop policy if exists inpatient_bed_waitlist_update on hospital.inpatient_bed_waitlist;
create policy inpatient_bed_waitlist_update on hospital.inpatient_bed_waitlist
for update to authenticated
using (
  status = 'waiting'
  and core.has_org_permission(organization_id, 'hospital.beds.manage')
  and core.has_facility_department_access(organization_id, facility_id, department_id)
)
with check (
  status in ('cancelled','fulfilled')
  and resolved_by = (select auth.uid())
  and resolved_at is not null
  and core.has_org_permission(organization_id, 'hospital.beds.manage')
  and core.has_facility_department_access(organization_id, facility_id, department_id)
);
revoke all on hospital.inpatient_bed_waitlist from anon, authenticated;
grant select, insert, update on hospital.inpatient_bed_waitlist to authenticated;

create or replace function hospital.guard_inpatient_bed_waitlist_update()
returns trigger
language plpgsql
security invoker
set search_path = pg_catalog, hospital
as $$
begin
  if (new.id, new.organization_id, new.facility_id, new.department_id, new.patient_id,
      new.requested_ward_id, new.requested_bed_type, new.priority, new.clinical_reason,
      new.notes, new.requested_at, new.created_by, new.created_at)
     is distinct from
     (old.id, old.organization_id, old.facility_id, old.department_id, old.patient_id,
      old.requested_ward_id, old.requested_bed_type, old.priority, old.clinical_reason,
      old.notes, old.requested_at, old.created_by, old.created_at) then
    raise exception 'Os dados originais da lista de espera são imutáveis.';
  end if;
  if old.status <> 'waiting'
     or new.status not in ('cancelled','fulfilled')
     or new.resolved_by is distinct from auth.uid()
     or new.resolved_at is null then
    raise exception 'Transição de estado da lista de espera não permitida.';
  end if;
  return new;
end;
$$;
drop trigger if exists inpatient_bed_waitlist_guard_update on hospital.inpatient_bed_waitlist;
create trigger inpatient_bed_waitlist_guard_update
before update on hospital.inpatient_bed_waitlist
for each row execute function hospital.guard_inpatient_bed_waitlist_update();
