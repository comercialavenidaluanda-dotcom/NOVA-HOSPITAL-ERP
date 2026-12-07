
create schema if not exists psychology;

create table if not exists psychology.clinics (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id),
  facility_id uuid,
  department_id uuid,
  clinic_code text not null,
  name text not null,
  operating_mode text not null check (operating_mode in ('independent_clinic','hospital_department')),
  timezone text not null default 'Africa/Luanda',
  status text not null default 'active' check (status in ('active','inactive','suspended')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (organization_id, clinic_code),
  unique (id, organization_id),
  check (
    (operating_mode = 'independent_clinic' and facility_id is null and department_id is null)
    or
    (operating_mode = 'hospital_department' and facility_id is not null and department_id is not null)
  ),
  foreign key (facility_id, organization_id) references core.facilities(id, organization_id),
  foreign key (department_id, organization_id) references core.departments(id, organization_id)
);

create table if not exists psychology.services (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id),
  clinic_id uuid not null,
  service_code text not null,
  name text not null,
  category text not null check (category in (
    'clinical_psychology','child_development','neuropsychology','speech_language',
    'occupational_therapy','behavioral_intervention','early_intervention',
    'psychopedagogy','family_guidance','psychomotor','social_skills','other'
  )),
  description text,
  min_age_months integer check (min_age_months is null or min_age_months >= 0),
  max_age_months integer check (max_age_months is null or max_age_months >= 0),
  duration_minutes integer not null default 50 check (duration_minutes between 5 and 480),
  price_amount numeric(12,2) check (price_amount is null or price_amount >= 0),
  currency char(3) not null default 'AOA',
  requires_guardian boolean not null default true,
  status text not null default 'active' check (status in ('active','inactive','archived')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (clinic_id, service_code),
  unique (id, organization_id),
  foreign key (clinic_id, organization_id) references psychology.clinics(id, organization_id),
  check (max_age_months is null or min_age_months is null or max_age_months >= min_age_months)
);

create table if not exists psychology.patients (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id),
  clinic_id uuid not null,
  patient_code text not null,
  full_name text not null,
  preferred_name text,
  birth_date date not null,
  sex text check (sex is null or sex in ('female','male','not_disclosed')),
  preferred_language text not null default 'pt-AO',
  contact_phone text,
  contact_email text,
  status text not null default 'active' check (status in ('active','inactive','discharged','archived')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (clinic_id, patient_code),
  unique (id, organization_id),
  foreign key (clinic_id, organization_id) references psychology.clinics(id, organization_id)
);

create table if not exists psychology.guardians (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id),
  full_name text not null,
  relationship_to_child text not null,
  phone text,
  email text,
  user_id uuid references auth.users(id),
  status text not null default 'active' check (status in ('active','inactive')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, organization_id)
);

create table if not exists psychology.patient_guardians (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id),
  patient_id uuid not null,
  guardian_id uuid not null,
  is_primary boolean not null default false,
  has_legal_authority boolean not null default false,
  may_receive_reports boolean not null default false,
  may_book_sessions boolean not null default true,
  created_at timestamptz not null default now(),
  unique (patient_id, guardian_id),
  foreign key (patient_id, organization_id) references psychology.patients(id, organization_id),
  foreign key (guardian_id, organization_id) references psychology.guardians(id, organization_id)
);

create table if not exists psychology.consents (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id),
  patient_id uuid not null,
  guardian_id uuid,
  consent_type text not null check (consent_type in (
    'assessment','psychological_intervention','data_processing','report_sharing',
    'school_communication','image_audio_recording','telehealth','other'
  )),
  status text not null default 'pending' check (status in ('pending','granted','denied','withdrawn','expired')),
  signed_at timestamptz,
  expires_at timestamptz,
  document_path text,
  notes text,
  recorded_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  foreign key (patient_id, organization_id) references psychology.patients(id, organization_id),
  foreign key (guardian_id, organization_id) references psychology.guardians(id, organization_id),
  check (expires_at is null or signed_at is null or expires_at >= signed_at)
);

create table if not exists psychology.appointments (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id),
  clinic_id uuid not null,
  patient_id uuid not null,
  service_id uuid,
  professional_id uuid,
  facility_id uuid,
  department_id uuid,
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  status text not null default 'scheduled' check (status in (
    'requested','scheduled','confirmed','checked_in','in_progress','completed','cancelled','no_show'
  )),
  appointment_kind text not null default 'in_person' check (appointment_kind in ('in_person','online','home_visit','family_meeting','school_visit')),
  room_label text,
  booking_notes text,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, organization_id),
  foreign key (clinic_id, organization_id) references psychology.clinics(id, organization_id),
  foreign key (patient_id, organization_id) references psychology.patients(id, organization_id),
  foreign key (service_id, organization_id) references psychology.services(id, organization_id),
  foreign key (facility_id, organization_id) references core.facilities(id, organization_id),
  foreign key (department_id, organization_id) references core.departments(id, organization_id),
  check (ends_at > starts_at),
  check ((facility_id is null and department_id is null) or (facility_id is not null and department_id is not null))
);

create table if not exists psychology.assessments (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id),
  patient_id uuid not null,
  clinic_id uuid not null,
  professional_id uuid,
  assessment_type text not null check (assessment_type in (
    'initial','psychological','neuropsychological','developmental','speech_language',
    'occupational','psychopedagogical','behavioral','follow_up','other'
  )),
  assessed_on date not null default current_date,
  status text not null default 'draft' check (status in ('draft','in_progress','completed','reviewed','cancelled')),
  findings jsonb not null default '{}'::jsonb,
  recommendations jsonb not null default '[]'::jsonb,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, organization_id),
  foreign key (patient_id, organization_id) references psychology.patients(id, organization_id),
  foreign key (clinic_id, organization_id) references psychology.clinics(id, organization_id)
);

create table if not exists psychology.care_plans (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id),
  patient_id uuid not null,
  clinic_id uuid not null,
  lead_professional_id uuid,
  title text not null,
  clinical_summary text,
  goals jsonb not null default '[]'::jsonb,
  strategies jsonb not null default '[]'::jsonb,
  start_date date not null default current_date,
  review_date date,
  end_date date,
  status text not null default 'draft' check (status in ('draft','active','on_hold','completed','discontinued')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, organization_id),
  foreign key (patient_id, organization_id) references psychology.patients(id, organization_id),
  foreign key (clinic_id, organization_id) references psychology.clinics(id, organization_id),
  check (review_date is null or review_date >= start_date),
  check (end_date is null or end_date >= start_date)
);

create table if not exists psychology.sessions (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id),
  appointment_id uuid,
  patient_id uuid not null,
  clinic_id uuid not null,
  professional_id uuid,
  care_plan_id uuid,
  session_type text not null default 'individual' check (session_type in ('individual','family','group','parent_guidance','multidisciplinary')),
  started_at timestamptz,
  ended_at timestamptz,
  status text not null default 'planned' check (status in ('planned','in_progress','completed','cancelled','no_show')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, organization_id),
  foreign key (appointment_id, organization_id) references psychology.appointments(id, organization_id),
  foreign key (patient_id, organization_id) references psychology.patients(id, organization_id),
  foreign key (clinic_id, organization_id) references psychology.clinics(id, organization_id),
  foreign key (care_plan_id, organization_id) references psychology.care_plans(id, organization_id),
  check (ended_at is null or started_at is null or ended_at >= started_at)
);

create table if not exists psychology.session_notes (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id),
  session_id uuid not null,
  patient_id uuid not null,
  author_professional_id uuid,
  clinical_note text not null,
  observations jsonb not null default '{}'::jsonb,
  interventions jsonb not null default '[]'::jsonb,
  response_to_intervention text,
  home_guidance text,
  next_steps text,
  confidentiality_level text not null default 'restricted' check (confidentiality_level in ('restricted','clinical_team')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (session_id, organization_id) references psychology.sessions(id, organization_id),
  foreign key (patient_id, organization_id) references psychology.patients(id, organization_id)
);

create index if not exists psychology_services_org_clinic_status_idx on psychology.services(organization_id, clinic_id, status);
create index if not exists psychology_patients_org_clinic_name_idx on psychology.patients(organization_id, clinic_id, full_name);
create index if not exists psychology_guardians_org_user_idx on psychology.guardians(organization_id, user_id);
create index if not exists psychology_patient_guardians_patient_idx on psychology.patient_guardians(organization_id, patient_id);
create index if not exists psychology_consents_patient_status_idx on psychology.consents(organization_id, patient_id, status);
create index if not exists psychology_appointments_schedule_idx on psychology.appointments(organization_id, clinic_id, starts_at, status);
create index if not exists psychology_appointments_patient_idx on psychology.appointments(organization_id, patient_id, starts_at desc);
create index if not exists psychology_assessments_patient_idx on psychology.assessments(organization_id, patient_id, assessed_on desc);
create index if not exists psychology_care_plans_patient_idx on psychology.care_plans(organization_id, patient_id, status);
create index if not exists psychology_sessions_patient_idx on psychology.sessions(organization_id, patient_id, created_at desc);
create index if not exists psychology_session_notes_patient_idx on psychology.session_notes(organization_id, patient_id, created_at desc);

insert into core.permissions(permission_code, description, domain)
values
 ('psychology.read','Consultar módulo de Psicologia e Desenvolvimento','psychology'),
 ('psychology.manage','Gerir clínicas, catálogo, pacientes, agenda e operações de Psicologia','psychology'),
 ('psychology.clinical.read','Consultar registos clínicos de Psicologia','psychology'),
 ('psychology.clinical.write','Criar e atualizar registos clínicos de Psicologia','psychology'),
 ('psychology.reports.manage','Gerir relatórios clínicos e partilhas autorizadas','psychology'),
 ('psychology.billing.read','Consultar faturação de Psicologia','psychology'),
 ('psychology.billing.manage','Gerir faturação de Psicologia','psychology')
on conflict (permission_code) do nothing;

insert into core.role_permissions(role_id, permission_id)
select r.id, p.id
from core.roles r
join core.permissions p on p.permission_code in (
 'psychology.read','psychology.manage','psychology.clinical.read',
 'psychology.clinical.write','psychology.reports.manage',
 'psychology.billing.read','psychology.billing.manage'
)
where r.role_key in ('group_owner','hospital_admin')
on conflict do nothing;

alter table psychology.clinics enable row level security;
alter table psychology.clinics force row level security;
alter table psychology.services enable row level security;
alter table psychology.services force row level security;
alter table psychology.patients enable row level security;
alter table psychology.patients force row level security;
alter table psychology.guardians enable row level security;
alter table psychology.guardians force row level security;
alter table psychology.patient_guardians enable row level security;
alter table psychology.patient_guardians force row level security;
alter table psychology.consents enable row level security;
alter table psychology.consents force row level security;
alter table psychology.appointments enable row level security;
alter table psychology.appointments force row level security;
alter table psychology.assessments enable row level security;
alter table psychology.assessments force row level security;
alter table psychology.care_plans enable row level security;
alter table psychology.care_plans force row level security;
alter table psychology.sessions enable row level security;
alter table psychology.sessions force row level security;
alter table psychology.session_notes enable row level security;
alter table psychology.session_notes force row level security;

create policy clinics_read on psychology.clinics for select to authenticated
using (core.is_org_member(organization_id) and core.has_org_permission(organization_id,'psychology.read'));
create policy clinics_manage on psychology.clinics for all to authenticated
using (core.has_org_permission(organization_id,'psychology.manage'))
with check (core.has_org_permission(organization_id,'psychology.manage'));

create policy services_read on psychology.services for select to authenticated
using (core.is_org_member(organization_id) and core.has_org_permission(organization_id,'psychology.read'));
create policy services_manage on psychology.services for all to authenticated
using (core.has_org_permission(organization_id,'psychology.manage'))
with check (core.has_org_permission(organization_id,'psychology.manage'));

create policy patients_read on psychology.patients for select to authenticated
using (core.is_org_member(organization_id) and core.has_org_permission(organization_id,'psychology.read'));
create policy patients_manage on psychology.patients for all to authenticated
using (core.has_org_permission(organization_id,'psychology.manage'))
with check (core.has_org_permission(organization_id,'psychology.manage'));

create policy guardians_read on psychology.guardians for select to authenticated
using (core.is_org_member(organization_id) and core.has_org_permission(organization_id,'psychology.read'));
create policy guardians_manage on psychology.guardians for all to authenticated
using (core.has_org_permission(organization_id,'psychology.manage'))
with check (core.has_org_permission(organization_id,'psychology.manage'));

create policy patient_guardians_read on psychology.patient_guardians for select to authenticated
using (core.is_org_member(organization_id) and core.has_org_permission(organization_id,'psychology.read'));
create policy patient_guardians_manage on psychology.patient_guardians for all to authenticated
using (core.has_org_permission(organization_id,'psychology.manage'))
with check (core.has_org_permission(organization_id,'psychology.manage'));

create policy consents_clinical_read on psychology.consents for select to authenticated
using (core.is_org_member(organization_id) and core.has_org_permission(organization_id,'psychology.clinical.read'));
create policy consents_manage on psychology.consents for all to authenticated
using (core.has_org_permission(organization_id,'psychology.manage') or core.has_org_permission(organization_id,'psychology.clinical.write'))
with check (core.has_org_permission(organization_id,'psychology.manage') or core.has_org_permission(organization_id,'psychology.clinical.write'));

create policy appointments_read on psychology.appointments for select to authenticated
using (core.is_org_member(organization_id) and core.has_org_permission(organization_id,'psychology.read'));
create policy appointments_manage on psychology.appointments for all to authenticated
using (core.has_org_permission(organization_id,'psychology.manage'))
with check (core.has_org_permission(organization_id,'psychology.manage'));

create policy assessments_clinical_read on psychology.assessments for select to authenticated
using (core.is_org_member(organization_id) and core.has_org_permission(organization_id,'psychology.clinical.read'));
create policy assessments_clinical_manage on psychology.assessments for all to authenticated
using (core.has_org_permission(organization_id,'psychology.clinical.write'))
with check (core.has_org_permission(organization_id,'psychology.clinical.write'));

create policy care_plans_clinical_read on psychology.care_plans for select to authenticated
using (core.is_org_member(organization_id) and core.has_org_permission(organization_id,'psychology.clinical.read'));
create policy care_plans_clinical_manage on psychology.care_plans for all to authenticated
using (core.has_org_permission(organization_id,'psychology.clinical.write'))
with check (core.has_org_permission(organization_id,'psychology.clinical.write'));

create policy sessions_clinical_read on psychology.sessions for select to authenticated
using (core.is_org_member(organization_id) and core.has_org_permission(organization_id,'psychology.clinical.read'));
create policy sessions_clinical_manage on psychology.sessions for all to authenticated
using (core.has_org_permission(organization_id,'psychology.clinical.write'))
with check (core.has_org_permission(organization_id,'psychology.clinical.write'));

create policy session_notes_clinical_read on psychology.session_notes for select to authenticated
using (core.is_org_member(organization_id) and core.has_org_permission(organization_id,'psychology.clinical.read'));
create policy session_notes_clinical_manage on psychology.session_notes for all to authenticated
using (core.has_org_permission(organization_id,'psychology.clinical.write'))
with check (core.has_org_permission(organization_id,'psychology.clinical.write'));

grant usage on schema psychology to authenticated;
grant select, insert, update, delete on all tables in schema psychology to authenticated;
