
create table if not exists psychology.specialties (
 id uuid primary key default gen_random_uuid(),
 specialty_code text not null unique,
 name text not null,
 description text,
 status text not null default 'active' check(status in ('active','inactive')),
 created_at timestamptz not null default now()
);
insert into psychology.specialties(specialty_code,name,description) values
 ('PSY-CLIN','Psicologia Clínica','Avaliação e intervenção psicológica'),
 ('PSY-CHILD','Psicologia Infantil','Intervenção psicológica na infância'),
 ('NEUROPSY','Neuropsicologia','Avaliação cognitiva e neuropsicológica'),
 ('SPEECH','Terapia da Fala e Linguagem','Comunicação, fala e linguagem'),
 ('OCCUP','Terapia Ocupacional','Autonomia e competências funcionais'),
 ('PSYCHOPED','Psicopedagogia','Aprendizagem e apoio psicopedagógico'),
 ('BEHAV','Intervenção Comportamental','Intervenção individualizada'),
 ('EARLY','Intervenção Precoce','Desenvolvimento na primeira infância'),
 ('PSYCHOM','Psicomotricidade','Desenvolvimento psicomotor'),
 ('FAMILY','Orientação Familiar','Apoio parental e familiar')
on conflict(specialty_code) do nothing;

create table if not exists psychology.professionals (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null references core.organizations(id),
 user_id uuid not null references auth.users(id) on delete restrict,
 professional_code text not null,
 full_name text not null,
 professional_type text not null check(professional_type in ('psychologist','speech_therapist','occupational_therapist','psychopedagogue','behavioral_therapist','early_interventionist','psychomotor_therapist','family_counselor','other')),
 specialty_id uuid references psychology.specialties(id),
 registration_number text,
 registration_body text,
 registration_expires_on date,
 status text not null default 'pending' check(status in ('pending','active','suspended','inactive')),
 created_by uuid references auth.users(id),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(organization_id,professional_code),
 unique(organization_id,user_id),
 unique(id,organization_id)
);

create table if not exists psychology.professional_clinics (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null references core.organizations(id),
 professional_id uuid not null,
 clinic_id uuid not null,
 status text not null default 'active' check(status in ('active','inactive')),
 assigned_at timestamptz not null default now(),
 assigned_by uuid references auth.users(id),
 unique(professional_id,clinic_id),
 foreign key(professional_id,organization_id) references psychology.professionals(id,organization_id),
 foreign key(clinic_id,organization_id) references psychology.clinics(id,organization_id)
);

create table if not exists psychology.professional_services (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null references core.organizations(id),
 professional_id uuid not null,
 clinic_id uuid not null,
 service_id uuid not null,
 status text not null default 'active' check(status in ('active','inactive')),
 assigned_at timestamptz not null default now(),
 assigned_by uuid references auth.users(id),
 unique(professional_id,service_id),
 foreign key(professional_id,organization_id) references psychology.professionals(id,organization_id),
 foreign key(clinic_id,organization_id) references psychology.clinics(id,organization_id),
 foreign key(service_id,organization_id) references psychology.services(id,organization_id)
);

create table if not exists psychology.patient_care_team (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null references core.organizations(id),
 patient_id uuid not null,
 clinic_id uuid not null,
 professional_id uuid not null,
 team_role text not null default 'treating_professional' check(team_role in ('lead_professional','treating_professional','consultant','supervisor')),
 status text not null default 'active' check(status in ('active','ended')),
 assigned_from date not null default current_date,
 assigned_until date,
 assigned_by uuid references auth.users(id),
 created_at timestamptz not null default now(),
 foreign key(patient_id,organization_id) references psychology.patients(id,organization_id),
 foreign key(clinic_id,organization_id) references psychology.clinics(id,organization_id),
 foreign key(professional_id,organization_id) references psychology.professionals(id,organization_id),
 check(assigned_until is null or assigned_until>=assigned_from)
);
create unique index if not exists psychology_patient_care_team_active_uq on psychology.patient_care_team(patient_id,professional_id) where status='active';
create index if not exists psychology_professionals_org_status_idx on psychology.professionals(organization_id,status,professional_type);
create index if not exists psychology_professional_clinics_clinic_idx on psychology.professional_clinics(organization_id,clinic_id,status);
create index if not exists psychology_professional_services_service_idx on psychology.professional_services(organization_id,clinic_id,service_id,status);
create index if not exists psychology_patient_care_team_patient_idx on psychology.patient_care_team(organization_id,patient_id,status);
create index if not exists psychology_patient_care_team_professional_idx on psychology.patient_care_team(organization_id,professional_id,status);

alter table psychology.appointments add constraint appointments_professional_org_fk foreign key(professional_id,organization_id) references psychology.professionals(id,organization_id);
alter table psychology.assessments add constraint assessments_professional_org_fk foreign key(professional_id,organization_id) references psychology.professionals(id,organization_id);
alter table psychology.care_plans add constraint care_plans_lead_professional_org_fk foreign key(lead_professional_id,organization_id) references psychology.professionals(id,organization_id);
alter table psychology.sessions add constraint sessions_professional_org_fk foreign key(professional_id,organization_id) references psychology.professionals(id,organization_id);
alter table psychology.session_notes add constraint session_notes_author_professional_org_fk foreign key(author_professional_id,organization_id) references psychology.professionals(id,organization_id);

insert into core.permissions(permission_code,description,domain) values
 ('psychology.team.read','Consultar profissionais e equipas de Psicologia','psychology'),
 ('psychology.team.manage','Gerir profissionais, especialidades e afetações','psychology'),
 ('psychology.patients.register','Registar pacientes e responsáveis','psychology'),
 ('psychology.schedule.read','Consultar agenda e marcações autorizadas','psychology'),
 ('psychology.schedule.manage','Gerir agenda e marcações','psychology'),
 ('psychology.clinical.supervise','Supervisionar processos clínicos de Psicologia','psychology')
on conflict(permission_code) do nothing;

insert into core.roles(organization_id,role_key,display_name,description,is_system,status)
select '116dfb29-ec22-4aef-9eb3-cc5f5cd064eb'::uuid,v.role_key,v.display_name,v.description,false,'active'
from (values
 ('psychology_manager','Gestor de Psicologia','Gestão operacional e supervisão clínica'),
 ('psychologist','Psicólogo','Profissional de psicologia clínica'),
 ('speech_therapist','Terapeuta da Fala','Profissional de fala e linguagem'),
 ('occupational_therapist','Terapeuta Ocupacional','Profissional de terapia ocupacional'),
 ('psychopedagogue','Psicopedagogo','Profissional de psicopedagogia'),
 ('behavioral_therapist','Terapeuta Comportamental','Intervenção comportamental'),
 ('early_interventionist','Técnico de Intervenção Precoce','Intervenção precoce'),
 ('psychology_receptionist','Rececionista de Psicologia','Acesso administrativo e agenda')
) v(role_key,display_name,description)
where not exists(select 1 from core.roles r where r.organization_id='116dfb29-ec22-4aef-9eb3-cc5f5cd064eb'::uuid and r.role_key=v.role_key);

insert into core.role_permissions(role_id,permission_id)
select r.id,p.id from core.roles r join core.permissions p on
 (r.role_key in ('group_owner','hospital_admin','psychology_manager') and p.permission_code like 'psychology.%')
 or (r.role_key in ('psychologist','speech_therapist','occupational_therapist','psychopedagogue','behavioral_therapist','early_interventionist') and p.permission_code in ('psychology.team.read','psychology.schedule.read','psychology.clinical.read','psychology.clinical.write'))
 or (r.role_key='psychology_receptionist' and p.permission_code in ('psychology.schedule.read','psychology.schedule.manage','psychology.patients.register'))
where r.organization_id='116dfb29-ec22-4aef-9eb3-cc5f5cd064eb'
on conflict do nothing;

create or replace function psychology.can_access_patient(p_organization_id uuid,p_patient_id uuid)
returns boolean language sql stable security definer
set search_path=pg_catalog,psychology,core
as $$
 select core.has_org_permission(p_organization_id,'psychology.clinical.supervise')
 or exists(
   select 1 from psychology.patient_care_team t
   join psychology.professionals pr on pr.id=t.professional_id and pr.organization_id=t.organization_id
   where t.organization_id=p_organization_id and t.patient_id=p_patient_id
    and t.status='active' and (t.assigned_until is null or t.assigned_until>=current_date)
    and pr.user_id=auth.uid() and pr.status='active'
 );
$$;
revoke all on function psychology.can_access_patient(uuid,uuid) from public;
grant execute on function psychology.can_access_patient(uuid,uuid) to authenticated;

alter table psychology.specialties enable row level security;
alter table psychology.specialties force row level security;
alter table psychology.professionals enable row level security;
alter table psychology.professionals force row level security;
alter table psychology.professional_clinics enable row level security;
alter table psychology.professional_clinics force row level security;
alter table psychology.professional_services enable row level security;
alter table psychology.professional_services force row level security;
alter table psychology.patient_care_team enable row level security;
alter table psychology.patient_care_team force row level security;
