
-- NOVA HOSPITAL ERP — Phase 3.1 central patient registry
-- Additive migration: preserves all existing Psychology records and identifiers.

create table if not exists patient.records (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id) on delete restrict,
  patient_number text not null,
  full_name text not null,
  preferred_name text,
  birth_date date,
  sex text,
  preferred_language text not null default 'pt-AO',
  contact_phone text,
  contact_email text,
  address jsonb not null default '{}'::jsonb,
  record_status text not null default 'active'
    check (record_status in ('active','inactive','deceased','merged')),
  registration_source text not null default 'manual',
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint patient_records_org_number_uk unique (organization_id, patient_number),
  constraint patient_records_id_org_uk unique (id, organization_id)
);

create table if not exists patient.module_links (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id) on delete restrict,
  patient_id uuid not null,
  module_key text not null,
  source_record_id uuid not null,
  created_at timestamptz not null default now(),
  constraint patient_module_links_patient_fk
    foreign key (patient_id, organization_id)
    references patient.records(id, organization_id) on delete restrict,
  constraint patient_module_links_source_uk
    unique (organization_id, module_key, source_record_id)
);

create index if not exists patient_records_org_name_idx
  on patient.records (organization_id, lower(full_name));
create index if not exists patient_records_org_birth_idx
  on patient.records (organization_id, birth_date);
create index if not exists patient_module_links_patient_idx
  on patient.module_links (patient_id, organization_id);
create index if not exists patient_module_links_source_idx
  on patient.module_links (organization_id, module_key, source_record_id);

alter table patient.records enable row level security;
alter table patient.records force row level security;
alter table patient.module_links enable row level security;
alter table patient.module_links force row level security;

drop policy if exists patient_records_directory_read on patient.records;
create policy patient_records_directory_read
on patient.records for select to authenticated
using (
  core.has_org_permission(organization_id, 'patients.directory.read')
  or core.has_org_permission(organization_id, 'patients.directory.register')
  or core.has_org_permission(organization_id, 'patients.directory.manage')
);

drop policy if exists patient_records_register on patient.records;
create policy patient_records_register
on patient.records for insert to authenticated
with check (
  core.has_org_permission(organization_id, 'patients.directory.register')
  or core.has_org_permission(organization_id, 'patients.directory.manage')
);

drop policy if exists patient_records_manage on patient.records;
create policy patient_records_manage
on patient.records for update to authenticated
using (core.has_org_permission(organization_id, 'patients.directory.manage'))
with check (core.has_org_permission(organization_id, 'patients.directory.manage'));

-- Module crosswalk is intentionally backend-only; do not expose it to browser clients.
revoke all on patient.module_links from anon, authenticated;
revoke all on patient.records from anon, authenticated;
grant select, insert, update on patient.records to service_role;
grant select, insert, update on patient.module_links to service_role;
grant usage on schema patient to service_role;

-- Add central identity link without changing the legacy Psychology patient PK or child FKs.
alter table psychology.patients
  add column if not exists master_patient_id uuid;

-- Seed the central registry from the existing Psychology patient data.
insert into patient.records (
  organization_id, patient_number, full_name, preferred_name, birth_date,
  sex, preferred_language, contact_phone, contact_email,
  record_status, registration_source, created_by
)
select
  p.organization_id,
  'NOVA-' || upper(substr(replace(p.id::text, '-', ''), 1, 12)),
  p.full_name, p.preferred_name, p.birth_date, p.sex,
  p.preferred_language, p.contact_phone, p.contact_email,
  case when p.status = 'active' then 'active' else 'inactive' end,
  'psychology_import', p.created_by
from psychology.patients p
where not exists (
  select 1 from patient.module_links ml
  where ml.organization_id = p.organization_id
    and ml.module_key = 'psychology'
    and ml.source_record_id = p.id
);

-- Link legacy Psychology patient rows to their central identity records.
insert into patient.module_links (organization_id, patient_id, module_key, source_record_id)
select p.organization_id, pr.id, 'psychology', p.id
from psychology.patients p
join patient.records pr
  on pr.organization_id = p.organization_id
 and pr.registration_source = 'psychology_import'
 and pr.patient_number = 'NOVA-' || upper(substr(replace(p.id::text, '-', ''), 1, 12))
where not exists (
  select 1 from patient.module_links ml
  where ml.organization_id = p.organization_id
    and ml.module_key = 'psychology'
    and ml.source_record_id = p.id
);

update psychology.patients p
set master_patient_id = ml.patient_id
from patient.module_links ml
where ml.organization_id = p.organization_id
  and ml.module_key = 'psychology'
  and ml.source_record_id = p.id
  and p.master_patient_id is null;

alter table psychology.patients
  add constraint psychology_patients_master_patient_fk
  foreign key (master_patient_id, organization_id)
  references patient.records(id, organization_id) on delete restrict;

create index if not exists psychology_patients_master_patient_idx
  on psychology.patients (master_patient_id, organization_id);

-- Patient-directory permissions are additive and scoped to the pilot organization roles.
insert into core.permissions (permission_code, description, domain)
values
  ('patients.directory.read', 'Consultar o cadastro central de pacientes', 'patient'),
  ('patients.directory.register', 'Registar pacientes no cadastro central', 'patient'),
  ('patients.directory.manage', 'Gerir e corrigir registos centrais de pacientes', 'patient')
on conflict (permission_code) do nothing;

insert into core.role_permissions (role_id, permission_id)
select r.id, p.id
from core.roles r
join core.permissions p on p.permission_code in (
  'patients.directory.read','patients.directory.register','patients.directory.manage'
)
where r.organization_id = '116dfb29-ec22-4aef-9eb3-cc5f5cd064eb'::uuid
  and r.role_key in ('group_owner','hospital_admin','psychology_manager')
on conflict do nothing;

insert into core.role_permissions (role_id, permission_id)
select r.id, p.id
from core.roles r
join core.permissions p on p.permission_code in (
  'patients.directory.read','patients.directory.register'
)
where r.organization_id = '116dfb29-ec22-4aef-9eb3-cc5f5cd064eb'::uuid
  and r.role_key in ('receptionist','psychology_receptionist')
on conflict do nothing;

insert into core.role_permissions (role_id, permission_id)
select r.id, p.id
from core.roles r
join core.permissions p on p.permission_code = 'patients.directory.read'
where r.organization_id = '116dfb29-ec22-4aef-9eb3-cc5f5cd064eb'::uuid
  and r.role_key in (
    'physician','nurse','diagnostic_technician','pharmacist',
    'psychologist','speech_therapist','occupational_therapist',
    'psychopedagogue','behavioral_therapist','early_interventionist',
    'department_manager'
  )
on conflict do nothing;
