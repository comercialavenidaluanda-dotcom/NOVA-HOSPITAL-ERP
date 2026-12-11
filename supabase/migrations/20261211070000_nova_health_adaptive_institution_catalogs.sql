-- NOVA HEALTH ERP: adaptive institutional configuration
-- Additive migration. Does not alter existing institution_type/service_lines constraints,
-- existing rows, registration RPCs, or production data.
begin;

create table if not exists core.health_institution_nature_catalog (
  code text primary key,
  display_name text not null,
  description text,
  is_active boolean not null default true,
  sort_order integer not null default 100,
  created_at timestamptz not null default now(),
  constraint health_institution_nature_code_format check (code ~ '^[a-z][a-z0-9_]*$')
);

create table if not exists core.health_establishment_type_catalog (
  code text primary key,
  display_name text not null,
  description text,
  legacy_institution_type text,
  is_active boolean not null default true,
  sort_order integer not null default 100,
  created_at timestamptz not null default now(),
  constraint health_establishment_type_code_format check (code ~ '^[a-z][a-z0-9_]*$')
);

create table if not exists core.health_specialty_catalog (
  code text primary key,
  display_name text not null,
  specialty_group text not null,
  description text,
  is_active boolean not null default true,
  sort_order integer not null default 100,
  created_at timestamptz not null default now(),
  constraint health_specialty_code_format check (code ~ '^[a-z][a-z0-9_]*$')
);

create table if not exists core.health_business_model_catalog (
  code text primary key,
  display_name text not null,
  description text,
  is_active boolean not null default true,
  sort_order integer not null default 100,
  created_at timestamptz not null default now(),
  constraint health_business_model_code_format check (code ~ '^[a-z][a-z0-9_]*$')
);

insert into core.health_institution_nature_catalog(code,display_name,description,sort_order) values
 ('private','Privada','Entidade de saúde de natureza privada.',10),
 ('public','Pública / Estado','Instituição integrada na Administração Pública.',20),
 ('public_private_partnership','Parceria público-privada','Entidade ou operação enquadrada numa parceria público-privada.',30),
 ('non_profit','Sem fins lucrativos','Entidade associativa, fundacional ou sem fins lucrativos.',40)
on conflict (code) do update set display_name=excluded.display_name, description=excluded.description, sort_order=excluded.sort_order;

insert into core.health_establishment_type_catalog(code,display_name,description,legacy_institution_type,sort_order) values
 ('health_center','Centro de saúde','Unidade de cuidados de saúde primários.',null,10),
 ('health_post','Posto de saúde','Unidade básica de prestação de cuidados.',null,20),
 ('medical_office','Consultório médico','Consultório de um ou mais profissionais.','medical_office',30),
 ('general_clinic','Clínica geral','Clínica de cuidados gerais.','clinic',40),
 ('specialty_clinic','Clínica especializada','Clínica centrada numa ou mais especialidades.','clinic',50),
 ('polyclinic','Policlínica','Unidade com várias especialidades.','polyclinic',60),
 ('hospital','Hospital','Unidade hospitalar.','hospital',70),
 ('maternity','Maternidade','Unidade de saúde materna e obstétrica.','maternity',80),
 ('diagnostic_center','Centro de diagnóstico','Unidade de diagnóstico clínico.','diagnostic_center',90),
 ('laboratory','Laboratório','Laboratório de análises ou diagnóstico.','diagnostic_center',100),
 ('imaging_center','Centro de imagiologia','Unidade de imagiologia e radiologia.','diagnostic_center',110),
 ('rehabilitation_center','Centro de reabilitação','Unidade de reabilitação e terapias.','rehabilitation_center',120),
 ('mental_health_center','Centro de saúde mental','Unidade especializada em saúde mental.','psychology_clinic',130),
 ('day_surgery','Centro de cirurgia de ambulatório','Unidade de cirurgia sem internamento prolongado.','day_surgery',140),
 ('home_care_provider','Prestador de cuidados domiciliários','Serviços clínicos prestados no domicílio.',null,150),
 ('occupational_health_provider','Medicina do trabalho','Prestador de saúde ocupacional.',null,160),
 ('health_network','Grupo ou rede de unidades','Entidade que gere várias unidades.','hospital_network',170),
 ('other','Outro tipo de instituição','Tipo de estabelecimento configurável.','other',999)
on conflict (code) do update set display_name=excluded.display_name, description=excluded.description,
 legacy_institution_type=excluded.legacy_institution_type, sort_order=excluded.sort_order;

insert into core.health_specialty_catalog(code,display_name,specialty_group,sort_order) values
 ('general_practice','Medicina geral e familiar','medical',10),
 ('internal_medicine','Medicina interna','medical',20),
 ('dentistry','Medicina dentária / Estomatologia','surgical',30),
 ('orthopedics_traumatology','Ortopedia e traumatologia','surgical',40),
 ('clinical_psychology','Psicologia clínica','mental_health',50),
 ('child_psychology','Psicologia infantil','mental_health',60),
 ('neuropsychology','Neuropsicologia','mental_health',70),
 ('psychiatry','Psiquiatria','mental_health',80),
 ('pediatrics','Pediatria','medical',90),
 ('neonatology','Neonatologia','medical',100),
 ('cardiology','Cardiologia','medical',110),
 ('neurology','Neurologia','medical',120),
 ('neurosurgery','Neurocirurgia','surgical',130),
 ('gynecology_obstetrics','Ginecologia e obstetrícia','medical',140),
 ('urology','Urologia','medical',150),
 ('ophthalmology','Oftalmologia','medical',160),
 ('otorhinolaryngology','Otorrinolaringologia','medical',170),
 ('dermatology','Dermatologia','medical',180),
 ('endocrinology','Endocrinologia','medical',190),
 ('pneumology','Pneumologia','medical',200),
 ('gastroenterology','Gastrenterologia','medical',210),
 ('nephrology','Nefrologia','medical',220),
 ('physiotherapy','Fisioterapia','rehabilitation',230),
 ('physical_rehabilitation','Medicina física e reabilitação','rehabilitation',240),
 ('occupational_therapy','Terapia ocupacional','rehabilitation',250),
 ('speech_therapy','Terapia da fala','rehabilitation',260),
 ('nutrition_dietetics','Nutrição e dietética','allied_health',270),
 ('nursing','Enfermagem','allied_health',280),
 ('vaccination','Vacinação','public_health',290),
 ('clinical_pathology','Análises clínicas','diagnostics',300),
 ('anatomic_pathology','Anatomia patológica','diagnostics',310),
 ('radiology_imaging','Radiologia e imagiologia','diagnostics',320),
 ('hemodialysis','Hemodiálise','medical',330),
 ('oncology','Oncologia','medical',340),
 ('palliative_care','Cuidados paliativos','medical',350),
 ('occupational_medicine','Medicina do trabalho','medical',360),
 ('sports_medicine','Medicina desportiva','medical',370),
 ('family_planning','Planeamento familiar','public_health',380),
 ('maternal_child_health','Saúde materno-infantil','public_health',390),
 ('aba_developmental_therapy','ABA e desenvolvimento infantil','therapy',400),
 ('other_specialty','Outra especialidade','other',999)
on conflict (code) do update set display_name=excluded.display_name, specialty_group=excluded.specialty_group, sort_order=excluded.sort_order;

insert into core.health_business_model_catalog(code,display_name,description,sort_order) values
 ('private_pay','Pagamento particular','Pagamento directo pelo utente.',10),
 ('insurance_conventions','Seguradoras e convenções','Facturação e cobrança através de seguradoras ou convenções.',20),
 ('corporate_contracts','Contratos empresariais','Prestação de serviços a empresas e organizações.',30),
 ('state_budget','Orçamento do Estado','Financiamento através de dotações públicas.',40),
 ('public_own_revenue','Receitas próprias públicas','Receitas próprias de instituições públicas.',50),
 ('program_project_funding','Programas e projectos','Financiamento afecto a programas ou projectos.',60),
 ('donations_subsidies','Doações e subvenções','Financiamento por doações ou subvenções.',70),
 ('mixed_funding','Financiamento misto','Combinação de duas ou mais fontes.',80)
on conflict (code) do update set display_name=excluded.display_name, description=excluded.description, sort_order=excluded.sort_order;

create table if not exists core.organization_business_profiles (
  organization_id uuid primary key references core.organizations(id) on delete restrict,
  institutional_nature text not null references core.health_institution_nature_catalog(code),
  establishment_type text not null references core.health_establishment_type_catalog(code),
  public_parent_authority text,
  public_supervising_entity text,
  public_budget_unit_code text,
  administrative_autonomy text check (administrative_autonomy in ('autonomous','dependent','shared','not_applicable')),
  financial_autonomy text check (financial_autonomy in ('autonomous','dependent','limited','shared','not_applicable')),
  other_establishment_description text,
  configuration_status text not null default 'draft' check (configuration_status in ('draft','submitted','verified','rejected')),
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint organization_business_profile_other_type_check
    check (establishment_type <> 'other' or nullif(btrim(other_establishment_description),'') is not null)
);

create table if not exists core.organization_business_models (
  organization_id uuid not null references core.organizations(id) on delete restrict,
  business_model_code text not null references core.health_business_model_catalog(code),
  is_primary boolean not null default false,
  notes text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (organization_id,business_model_code)
);
create unique index if not exists organization_business_models_one_primary
  on core.organization_business_models(organization_id) where is_primary;

create table if not exists core.organization_specialties (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id) on delete restrict,
  facility_id uuid,
  specialty_code text not null references core.health_specialty_catalog(code),
  enabled boolean not null default true,
  notes text,
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint organization_specialties_facility_org_fkey
    foreign key (facility_id,organization_id)
    references core.facilities(id,organization_id) on delete cascade
);
create unique index if not exists organization_specialties_scope_unique
  on core.organization_specialties(organization_id,specialty_code,coalesce(facility_id,'00000000-0000-0000-0000-000000000000'::uuid));

create index if not exists organization_specialties_org_enabled_idx
  on core.organization_specialties(organization_id,enabled,specialty_code);
create index if not exists organization_business_models_org_idx
  on core.organization_business_models(organization_id,business_model_code);

alter table core.health_institution_nature_catalog enable row level security;
alter table core.health_establishment_type_catalog enable row level security;
alter table core.health_specialty_catalog enable row level security;
alter table core.health_business_model_catalog enable row level security;
alter table core.organization_business_profiles enable row level security;
alter table core.organization_business_models enable row level security;
alter table core.organization_specialties enable row level security;

drop policy if exists health_institution_nature_catalog_read on core.health_institution_nature_catalog;
create policy health_institution_nature_catalog_read on core.health_institution_nature_catalog
 for select to authenticated using (is_active);
drop policy if exists health_establishment_type_catalog_read on core.health_establishment_type_catalog;
create policy health_establishment_type_catalog_read on core.health_establishment_type_catalog
 for select to authenticated using (is_active);
drop policy if exists health_specialty_catalog_read on core.health_specialty_catalog;
create policy health_specialty_catalog_read on core.health_specialty_catalog
 for select to authenticated using (is_active);
drop policy if exists health_business_model_catalog_read on core.health_business_model_catalog;
create policy health_business_model_catalog_read on core.health_business_model_catalog
 for select to authenticated using (is_active);

drop policy if exists organization_business_profiles_read on core.organization_business_profiles;
create policy organization_business_profiles_read on core.organization_business_profiles
 for select to authenticated using (core.is_org_member(organization_id));
drop policy if exists organization_business_profiles_insert on core.organization_business_profiles;
create policy organization_business_profiles_insert on core.organization_business_profiles
 for insert to authenticated with check (core.has_org_permission(organization_id,'org.manage'));
drop policy if exists organization_business_profiles_update on core.organization_business_profiles;
create policy organization_business_profiles_update on core.organization_business_profiles
 for update to authenticated using (core.has_org_permission(organization_id,'org.manage'))
 with check (core.has_org_permission(organization_id,'org.manage'));

drop policy if exists organization_business_models_read on core.organization_business_models;
create policy organization_business_models_read on core.organization_business_models
 for select to authenticated using (core.is_org_member(organization_id));
drop policy if exists organization_business_models_insert on core.organization_business_models;
create policy organization_business_models_insert on core.organization_business_models
 for insert to authenticated with check (core.has_org_permission(organization_id,'org.manage'));
drop policy if exists organization_business_models_update on core.organization_business_models;
create policy organization_business_models_update on core.organization_business_models
 for update to authenticated using (core.has_org_permission(organization_id,'org.manage'))
 with check (core.has_org_permission(organization_id,'org.manage'));
drop policy if exists organization_business_models_delete on core.organization_business_models;
create policy organization_business_models_delete on core.organization_business_models
 for delete to authenticated using (core.has_org_permission(organization_id,'org.manage'));

drop policy if exists organization_specialties_read on core.organization_specialties;
create policy organization_specialties_read on core.organization_specialties
 for select to authenticated using (core.is_org_member(organization_id));
drop policy if exists organization_specialties_insert on core.organization_specialties;
create policy organization_specialties_insert on core.organization_specialties
 for insert to authenticated with check (
   core.has_org_permission(organization_id,'services.manage')
   and (facility_id is null or exists (
     select 1 from core.facilities f where f.id=organization_specialties.facility_id and f.organization_id=organization_specialties.organization_id
   ))
 );
drop policy if exists organization_specialties_update on core.organization_specialties;
create policy organization_specialties_update on core.organization_specialties
 for update to authenticated using (core.has_org_permission(organization_id,'services.manage'))
 with check (
   core.has_org_permission(organization_id,'services.manage')
   and (facility_id is null or exists (
     select 1 from core.facilities f where f.id=organization_specialties.facility_id and f.organization_id=organization_specialties.organization_id
   ))
 );
drop policy if exists organization_specialties_delete on core.organization_specialties;
create policy organization_specialties_delete on core.organization_specialties
 for delete to authenticated using (core.has_org_permission(organization_id,'services.manage'));

grant select on core.health_institution_nature_catalog,
 core.health_establishment_type_catalog, core.health_specialty_catalog,
 core.health_business_model_catalog to authenticated;
grant select,insert,update on core.organization_business_profiles to authenticated;
grant select,insert,update,delete on core.organization_business_models to authenticated;
grant select,insert,update,delete on core.organization_specialties to authenticated;

commit;
