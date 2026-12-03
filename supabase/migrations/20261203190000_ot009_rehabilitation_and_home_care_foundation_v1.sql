-- NOVA HOSPITAL ERP · Reabilitação e Cuidados domiciliários · Fundação v1
create table if not exists hospital.rehabilitation_plans (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null references core.organizations(id),
 facility_id uuid not null references core.facilities(id),
 department_id uuid not null references core.departments(id),
 patient_id uuid not null references patient.records(id),
 referring_encounter_id uuid references clinical.encounters(id),
 responsible_professional_id uuid references hospital.professionals(id),
 plan_number text not null,
 referral_reason text not null,
 functional_assessment text,
 goals jsonb not null default '[]'::jsonb,
 precautions text,
 planned_frequency text,
 start_date date not null default current_date,
 review_date date,
 end_date date,
 status text not null default 'active' check(status in ('draft','active','paused','completed','cancelled')),
 created_by uuid not null default auth.uid() references auth.users(id),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(organization_id,plan_number),
 check(review_date is null or review_date>=start_date),
 check(end_date is null or end_date>=start_date)
);
create table if not exists hospital.rehabilitation_sessions (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null references core.organizations(id),
 facility_id uuid not null references core.facilities(id),
 department_id uuid not null references core.departments(id),
 plan_id uuid not null references hospital.rehabilitation_plans(id),
 patient_id uuid not null references patient.records(id),
 professional_id uuid references hospital.professionals(id),
 scheduled_at timestamptz not null,
 started_at timestamptz,
 completed_at timestamptz,
 session_type text not null,
 intervention_notes text,
 patient_response text,
 outcome_notes text,
 pain_score smallint check(pain_score between 0 and 10),
 status text not null default 'scheduled' check(status in ('scheduled','in_progress','completed','missed','cancelled')),
 created_by uuid not null default auth.uid() references auth.users(id),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table if not exists hospital.home_care_episodes (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null references core.organizations(id),
 facility_id uuid not null references core.facilities(id),
 department_id uuid not null references core.departments(id),
 patient_id uuid not null references patient.records(id),
 referring_encounter_id uuid references clinical.encounters(id),
 responsible_professional_id uuid references hospital.professionals(id),
 episode_number text not null,
 referral_reason text not null,
 home_address jsonb not null default '{}'::jsonb,
 access_instructions text,
 emergency_contact_name text,
 emergency_contact_phone text,
 care_plan text,
 risk_notes text,
 start_date date not null default current_date,
 review_date date,
 end_date date,
 status text not null default 'active' check(status in ('draft','active','paused','completed','cancelled')),
 created_by uuid not null default auth.uid() references auth.users(id),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(organization_id,episode_number),
 check(review_date is null or review_date>=start_date),
 check(end_date is null or end_date>=start_date)
);
create table if not exists hospital.home_care_visits (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null references core.organizations(id),
 facility_id uuid not null references core.facilities(id),
 department_id uuid not null references core.departments(id),
 episode_id uuid not null references hospital.home_care_episodes(id),
 patient_id uuid not null references patient.records(id),
 professional_id uuid references hospital.professionals(id),
 scheduled_at timestamptz not null,
 arrived_at timestamptz,
 departed_at timestamptz,
 visit_type text not null,
 observations text,
 interventions text,
 patient_response text,
 follow_up_required boolean not null default false,
 follow_up_notes text,
 status text not null default 'scheduled' check(status in ('scheduled','in_progress','completed','missed','cancelled')),
 created_by uuid not null default auth.uid() references auth.users(id),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create index if not exists rehabilitation_plans_org_patient_idx on hospital.rehabilitation_plans(organization_id,patient_id,status);
create index if not exists rehabilitation_sessions_org_schedule_idx on hospital.rehabilitation_sessions(organization_id,scheduled_at desc);
create index if not exists rehabilitation_sessions_plan_idx on hospital.rehabilitation_sessions(plan_id,scheduled_at desc);
create index if not exists home_care_episodes_org_patient_idx on hospital.home_care_episodes(organization_id,patient_id,status);
create index if not exists home_care_visits_org_schedule_idx on hospital.home_care_visits(organization_id,scheduled_at desc);
create index if not exists home_care_visits_episode_idx on hospital.home_care_visits(episode_id,scheduled_at desc);
insert into core.permissions(permission_code,description,domain)
values
 ('hospital.rehabilitation.read','Consultar planos e sessões de reabilitação','hospital'),
 ('hospital.rehabilitation.write','Criar e actualizar planos e sessões de reabilitação','hospital'),
 ('hospital.home_care.read','Consultar episódios e visitas domiciliárias','hospital'),
 ('hospital.home_care.write','Criar e actualizar episódios e visitas domiciliárias','hospital')
on conflict(permission_code) do nothing;
insert into core.role_permissions(role_id,permission_id)
select r.id,p.id from core.roles r cross join core.permissions p
where r.status='active' and (
 (p.permission_code in ('hospital.rehabilitation.read','hospital.rehabilitation.write')
  and r.role_key in ('group_owner','institution_admin','hospital_admin','department_manager','physician','nurse','occupational_therapist','speech_therapist','behavioral_therapist','early_interventionist'))
 or
 (p.permission_code in ('hospital.home_care.read','hospital.home_care.write')
  and r.role_key in ('group_owner','institution_admin','hospital_admin','department_manager','physician','nurse','occupational_therapist'))
) on conflict do nothing;
alter table hospital.rehabilitation_plans enable row level security;
alter table hospital.rehabilitation_plans force row level security;
alter table hospital.rehabilitation_sessions enable row level security;
alter table hospital.rehabilitation_sessions force row level security;
alter table hospital.home_care_episodes enable row level security;
alter table hospital.home_care_episodes force row level security;
alter table hospital.home_care_visits enable row level security;
alter table hospital.home_care_visits force row level security;
create policy rehabilitation_plans_read on hospital.rehabilitation_plans for select to authenticated using(core.has_org_permission(organization_id,'hospital.rehabilitation.read') and core.has_facility_department_access(organization_id,facility_id,department_id));
create policy rehabilitation_plans_insert on hospital.rehabilitation_plans for insert to authenticated with check(created_by=(select auth.uid()) and core.has_org_permission(organization_id,'hospital.rehabilitation.write') and core.has_facility_department_access(organization_id,facility_id,department_id) and exists(select 1 from patient.records p where p.id=patient_id and p.organization_id=organization_id));
create policy rehabilitation_plans_update on hospital.rehabilitation_plans for update to authenticated using(core.has_org_permission(organization_id,'hospital.rehabilitation.write') and core.has_facility_department_access(organization_id,facility_id,department_id)) with check(core.has_org_permission(organization_id,'hospital.rehabilitation.write') and core.has_facility_department_access(organization_id,facility_id,department_id));
create policy rehabilitation_sessions_read on hospital.rehabilitation_sessions for select to authenticated using(core.has_org_permission(organization_id,'hospital.rehabilitation.read') and core.has_facility_department_access(organization_id,facility_id,department_id));
create policy rehabilitation_sessions_insert on hospital.rehabilitation_sessions for insert to authenticated with check(created_by=(select auth.uid()) and core.has_org_permission(organization_id,'hospital.rehabilitation.write') and core.has_facility_department_access(organization_id,facility_id,department_id) and exists(select 1 from hospital.rehabilitation_plans p where p.id=plan_id and p.organization_id=organization_id and p.facility_id=facility_id and p.department_id=department_id and p.patient_id=patient_id));
create policy rehabilitation_sessions_update on hospital.rehabilitation_sessions for update to authenticated using(core.has_org_permission(organization_id,'hospital.rehabilitation.write') and core.has_facility_department_access(organization_id,facility_id,department_id)) with check(core.has_org_permission(organization_id,'hospital.rehabilitation.write') and core.has_facility_department_access(organization_id,facility_id,department_id));
create policy home_care_episodes_read on hospital.home_care_episodes for select to authenticated using(core.has_org_permission(organization_id,'hospital.home_care.read') and core.has_facility_department_access(organization_id,facility_id,department_id));
create policy home_care_episodes_insert on hospital.home_care_episodes for insert to authenticated with check(created_by=(select auth.uid()) and core.has_org_permission(organization_id,'hospital.home_care.write') and core.has_facility_department_access(organization_id,facility_id,department_id) and exists(select 1 from patient.records p where p.id=patient_id and p.organization_id=organization_id));
create policy home_care_episodes_update on hospital.home_care_episodes for update to authenticated using(core.has_org_permission(organization_id,'hospital.home_care.write') and core.has_facility_department_access(organization_id,facility_id,department_id)) with check(core.has_org_permission(organization_id,'hospital.home_care.write') and core.has_facility_department_access(organization_id,facility_id,department_id));
create policy home_care_visits_read on hospital.home_care_visits for select to authenticated using(core.has_org_permission(organization_id,'hospital.home_care.read') and core.has_facility_department_access(organization_id,facility_id,department_id));
create policy home_care_visits_insert on hospital.home_care_visits for insert to authenticated with check(created_by=(select auth.uid()) and core.has_org_permission(organization_id,'hospital.home_care.write') and core.has_facility_department_access(organization_id,facility_id,department_id) and exists(select 1 from hospital.home_care_episodes e where e.id=episode_id and e.organization_id=organization_id and e.facility_id=facility_id and e.department_id=department_id and e.patient_id=patient_id));
create policy home_care_visits_update on hospital.home_care_visits for update to authenticated using(core.has_org_permission(organization_id,'hospital.home_care.write') and core.has_facility_department_access(organization_id,facility_id,department_id)) with check(core.has_org_permission(organization_id,'hospital.home_care.write') and core.has_facility_department_access(organization_id,facility_id,department_id));
grant select,insert,update on hospital.rehabilitation_plans,hospital.rehabilitation_sessions,hospital.home_care_episodes,hospital.home_care_visits to authenticated;
revoke delete on hospital.rehabilitation_plans,hospital.rehabilitation_sessions,hospital.home_care_episodes,hospital.home_care_visits from anon,authenticated;
