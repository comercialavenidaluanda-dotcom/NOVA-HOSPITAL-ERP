
create table hospital.wards (
 id uuid primary key default gen_random_uuid(), organization_id uuid not null references core.organizations(id),
 facility_id uuid not null, department_id uuid not null, ward_code text not null, name text not null,
 ward_type text not null default 'general' check (ward_type in ('general','medical','surgical','pediatric','maternity','icu','nicu','isolation','emergency','rehabilitation','other')),
 gender_policy text not null default 'any' check (gender_policy in ('any','male','female','restricted')),
 status text not null default 'active' check (status in ('active','inactive','maintenance')),
 notes text, created_by uuid references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 constraint wards_facility_fk foreign key (facility_id,organization_id) references core.facilities(id,organization_id),
 constraint wards_department_fk foreign key (department_id,organization_id) references core.departments(id,organization_id),
 constraint wards_scope_unique unique(id,organization_id,facility_id,department_id),
 constraint wards_code_unique unique(organization_id,facility_id,ward_code),
 constraint wards_name_valid check(length(btrim(name)) between 2 and 120),
 constraint wards_code_valid check(length(btrim(ward_code)) between 2 and 30)
);
create table hospital.rooms (
 id uuid primary key default gen_random_uuid(), organization_id uuid not null references core.organizations(id),
 facility_id uuid not null, department_id uuid not null, ward_id uuid not null, room_code text not null,
 name text, floor_label text, room_type text not null default 'shared' check(room_type in ('single','shared','isolation','icu','procedure','other')),
 capacity integer not null default 1 check(capacity between 1 and 100),
 status text not null default 'active' check(status in ('active','inactive','maintenance')),
 notes text, created_by uuid references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 constraint rooms_ward_fk foreign key(ward_id,organization_id,facility_id,department_id) references hospital.wards(id,organization_id,facility_id,department_id),
 constraint rooms_scope_unique unique(id,organization_id,facility_id,department_id,ward_id),
 constraint rooms_code_unique unique(organization_id,facility_id,room_code),
 constraint rooms_code_valid check(length(btrim(room_code)) between 1 and 30)
);
create table hospital.beds (
 id uuid primary key default gen_random_uuid(), organization_id uuid not null references core.organizations(id),
 facility_id uuid not null, department_id uuid not null, ward_id uuid not null, room_id uuid not null,
 bed_code text not null, label text, bed_type text not null default 'standard' check(bed_type in ('standard','electric','pediatric','maternity','icu','bariatric','isolation','other')),
 status text not null default 'available' check(status in ('available','occupied','reserved','cleaning','maintenance','out_of_service')),
 is_active boolean not null default true, notes text, created_by uuid references auth.users(id),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 constraint beds_ward_fk foreign key(ward_id,organization_id,facility_id,department_id) references hospital.wards(id,organization_id,facility_id,department_id),
 constraint beds_room_fk foreign key(room_id,organization_id,facility_id,department_id,ward_id) references hospital.rooms(id,organization_id,facility_id,department_id,ward_id),
 constraint beds_scope_unique unique(id,organization_id,facility_id,department_id,ward_id),
 constraint beds_code_unique unique(organization_id,facility_id,bed_code),
 constraint beds_code_valid check(length(btrim(bed_code)) between 1 and 30)
);
create table hospital.inpatient_admissions (
 id uuid primary key default gen_random_uuid(), organization_id uuid not null references core.organizations(id),
 facility_id uuid not null, department_id uuid not null, patient_id uuid not null, encounter_id uuid,
 attending_professional_id uuid, admission_number text not null,
 admission_type text not null default 'elective' check(admission_type in ('emergency','elective','transfer','maternity','day_case','other')),
 admission_reason text not null, admitted_at timestamptz not null default now(),
 status text not null default 'admitted' check(status in ('admitted','discharged','cancelled')),
 current_bed_id uuid, current_ward_id uuid, expected_discharge_at timestamptz, discharged_at timestamptz,
 discharge_destination text, discharge_summary text, admitted_by uuid references auth.users(id), discharged_by uuid references auth.users(id),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 constraint inpatient_facility_fk foreign key(facility_id,organization_id) references core.facilities(id,organization_id),
 constraint inpatient_department_fk foreign key(department_id,organization_id) references core.departments(id,organization_id),
 constraint inpatient_patient_fk foreign key(patient_id,organization_id) references patient.records(id,organization_id),
 constraint inpatient_encounter_fk foreign key(encounter_id,organization_id) references clinical.encounters(id,organization_id),
 constraint inpatient_professional_fk foreign key(attending_professional_id,organization_id) references hospital.professionals(id,organization_id),
 constraint inpatient_bed_fk foreign key(current_bed_id,organization_id,facility_id,department_id,current_ward_id) references hospital.beds(id,organization_id,facility_id,department_id,ward_id),
 constraint inpatient_id_org_unique unique(id,organization_id),
 constraint inpatient_number_unique unique(organization_id,admission_number),
 constraint inpatient_discharge_state check((status='admitted' and discharged_at is null and current_bed_id is not null and current_ward_id is not null) or (status in ('discharged','cancelled') and current_bed_id is null and current_ward_id is null)),
 constraint inpatient_discharge_time check((status='discharged' and discharged_at is not null) or (status<>'discharged' and discharged_at is null)),
 constraint inpatient_reason_valid check(length(btrim(admission_reason)) between 3 and 2000)
);
create table hospital.inpatient_bed_movements (
 id uuid primary key default gen_random_uuid(), organization_id uuid not null references core.organizations(id),
 facility_id uuid not null, department_id uuid not null, admission_id uuid not null,
 from_bed_id uuid, from_ward_id uuid, to_bed_id uuid, to_ward_id uuid,
 movement_type text not null check(movement_type in ('initial_assignment','transfer','temporary_leave','return','discharge_release')),
 reason text, moved_at timestamptz not null default now(), moved_by uuid references auth.users(id),
 constraint movement_admission_fk foreign key(admission_id,organization_id) references hospital.inpatient_admissions(id,organization_id),
 constraint movement_from_bed_fk foreign key(from_bed_id,organization_id,facility_id,department_id,from_ward_id) references hospital.beds(id,organization_id,facility_id,department_id,ward_id),
 constraint movement_to_bed_fk foreign key(to_bed_id,organization_id,facility_id,department_id,to_ward_id) references hospital.beds(id,organization_id,facility_id,department_id,ward_id),
 constraint movement_destination_required check(movement_type='discharge_release' or to_bed_id is not null)
);
create table hospital.inpatient_events (
 id uuid primary key default gen_random_uuid(), organization_id uuid not null references core.organizations(id),
 facility_id uuid not null, department_id uuid not null, admission_id uuid not null,
 event_type text not null check(event_type in ('admitted','bed_assigned','transferred','discharged','cancelled','clinical_update')),
 previous_status text, new_status text, event_data jsonb not null default '{}'::jsonb,
 actor_user_id uuid references auth.users(id), occurred_at timestamptz not null default now(),
 constraint inpatient_event_admission_fk foreign key(admission_id,organization_id) references hospital.inpatient_admissions(id,organization_id)
);
create index wards_facility_status_idx on hospital.wards(organization_id,facility_id,status);
create index rooms_ward_status_idx on hospital.rooms(organization_id,ward_id,status);
create index beds_ward_status_idx on hospital.beds(organization_id,ward_id,status) where is_active;
create index beds_room_status_idx on hospital.beds(organization_id,room_id,status) where is_active;
create index inpatient_patient_status_idx on hospital.inpatient_admissions(organization_id,patient_id,status);
create index inpatient_facility_status_idx on hospital.inpatient_admissions(organization_id,facility_id,status,admitted_at desc);
create unique index inpatient_one_active_patient_idx on hospital.inpatient_admissions(organization_id,patient_id) where status='admitted';
create unique index inpatient_one_active_bed_idx on hospital.inpatient_admissions(organization_id,current_bed_id) where status='admitted';
create index inpatient_movements_time_idx on hospital.inpatient_bed_movements(organization_id,admission_id,moved_at desc);
create index inpatient_events_time_idx on hospital.inpatient_events(organization_id,admission_id,occurred_at desc);
alter table hospital.wards enable row level security; alter table hospital.wards force row level security;
alter table hospital.rooms enable row level security; alter table hospital.rooms force row level security;
alter table hospital.beds enable row level security; alter table hospital.beds force row level security;
alter table hospital.inpatient_admissions enable row level security; alter table hospital.inpatient_admissions force row level security;
alter table hospital.inpatient_bed_movements enable row level security; alter table hospital.inpatient_bed_movements force row level security;
alter table hospital.inpatient_events enable row level security; alter table hospital.inpatient_events force row level security;
grant usage on schema hospital to authenticated;
grant select,insert,update,delete on hospital.wards,hospital.rooms,hospital.beds to authenticated;
grant select on hospital.inpatient_admissions,hospital.inpatient_bed_movements,hospital.inpatient_events to authenticated;
create policy inpatient_wards_read on hospital.wards for select to authenticated using(core.has_org_permission(organization_id,'hospital.wards.read') and core.has_facility_department_access(organization_id,facility_id,department_id));
create policy inpatient_wards_manage on hospital.wards for all to authenticated using(core.has_org_permission(organization_id,'hospital.wards.manage') and core.has_facility_department_access(organization_id,facility_id,department_id)) with check(core.has_org_permission(organization_id,'hospital.wards.manage') and core.has_facility_department_access(organization_id,facility_id,department_id));
create policy inpatient_rooms_read on hospital.rooms for select to authenticated using(core.has_org_permission(organization_id,'hospital.rooms.read') and core.has_facility_department_access(organization_id,facility_id,department_id));
create policy inpatient_rooms_manage on hospital.rooms for all to authenticated using(core.has_org_permission(organization_id,'hospital.rooms.manage') and core.has_facility_department_access(organization_id,facility_id,department_id)) with check(core.has_org_permission(organization_id,'hospital.rooms.manage') and core.has_facility_department_access(organization_id,facility_id,department_id));
create policy inpatient_beds_read on hospital.beds for select to authenticated using(core.has_org_permission(organization_id,'hospital.beds.read') and core.has_facility_department_access(organization_id,facility_id,department_id));
create policy inpatient_beds_manage on hospital.beds for all to authenticated using(core.has_org_permission(organization_id,'hospital.beds.manage') and core.has_facility_department_access(organization_id,facility_id,department_id)) with check(core.has_org_permission(organization_id,'hospital.beds.manage') and core.has_facility_department_access(organization_id,facility_id,department_id));
create policy inpatient_admissions_read on hospital.inpatient_admissions for select to authenticated using(core.has_org_permission(organization_id,'hospital.inpatient.read') and core.has_facility_department_access(organization_id,facility_id,department_id));
create policy inpatient_movements_read on hospital.inpatient_bed_movements for select to authenticated using(core.has_org_permission(organization_id,'hospital.inpatient.read') and core.has_facility_department_access(organization_id,facility_id,department_id));
create policy inpatient_events_read on hospital.inpatient_events for select to authenticated using(core.has_org_permission(organization_id,'hospital.inpatient.read') and core.has_facility_department_access(organization_id,facility_id,department_id));
insert into core.permissions(permission_code,description,domain) values
('hospital.wards.read','Consultar enfermarias e unidades de internamento','hospital'),
('hospital.wards.manage','Criar e gerir enfermarias e unidades de internamento','hospital'),
('hospital.rooms.read','Consultar quartos de internamento','hospital'),
('hospital.rooms.manage','Criar e gerir quartos de internamento','hospital'),
('hospital.beds.read','Consultar camas e disponibilidade','hospital'),
('hospital.beds.manage','Criar e gerir camas e estados operacionais','hospital'),
('hospital.inpatient.read','Consultar admissões, internamentos e movimentos','hospital'),
('hospital.inpatient.manage','Registar e gerir admissões hospitalares','hospital'),
('hospital.inpatient.transfer','Transferir pacientes entre camas e enfermarias','hospital'),
('hospital.inpatient.discharge','Registar altas hospitalares','hospital')
on conflict(permission_code) do update set description=excluded.description,domain=excluded.domain;
insert into core.role_permissions(role_id,permission_id)
select r.id,p.id from core.roles r cross join core.permissions p
where r.organization_id='116dfb29-ec22-4aef-9eb3-cc5f5cd064eb'::uuid
and r.role_key in ('group_owner','hospital_admin')
and p.permission_code in ('hospital.wards.read','hospital.wards.manage','hospital.rooms.read','hospital.rooms.manage','hospital.beds.read','hospital.beds.manage','hospital.inpatient.read','hospital.inpatient.manage','hospital.inpatient.transfer','hospital.inpatient.discharge')
on conflict do nothing;
