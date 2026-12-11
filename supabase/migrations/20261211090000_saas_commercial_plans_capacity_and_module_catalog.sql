-- NOVA HOSPITAL ERP: commercial plan catalogue and capacity limits.
-- Additive only: preserves existing organization selections and legacy plan codes.
alter table core.saas_plan_catalog
  drop constraint if exists saas_plan_catalog_plan_code_check;

alter table core.saas_plan_catalog
  add constraint saas_plan_catalog_plan_code_check
  check (plan_code in ('essential','professional','institutional','enterprise'));

alter table core.saas_plan_catalog
  add column if not exists max_users integer,
  add column if not exists max_facilities integer,
  add column if not exists max_devices integer,
  add column if not exists max_concurrent_sessions integer,
  add column if not exists backup_frequency_hours integer,
  add column if not exists backup_retention_days integer,
  add column if not exists support_level text not null default 'business_hours',
  add column if not exists sort_order integer not null default 100;

alter table core.saas_plan_catalog
  add constraint saas_plan_catalog_capacity_positive_check
  check (
    (max_users is null or max_users > 0) and
    (max_facilities is null or max_facilities > 0) and
    (max_devices is null or max_devices > 0) and
    (max_concurrent_sessions is null or max_concurrent_sessions > 0) and
    (backup_frequency_hours is null or backup_frequency_hours > 0) and
    (backup_retention_days is null or backup_retention_days > 0)
  );

alter table core.saas_plan_catalog
  add constraint saas_plan_catalog_support_level_check
  check (support_level in ('business_hours','priority','dedicated'));

update core.saas_plan_catalog
set display_name = 'START',
    description = 'Plano de entrada para consultórios e pequenas clínicas.',
    price_amount = 75000,
    commercial_status = 'active',
    max_users = 5, max_facilities = 1, max_devices = 3,
    max_concurrent_sessions = 5,
    backup_frequency_hours = 6, backup_retention_days = 30,
    support_level = 'business_hours', sort_order = 10,
    updated_at = now()
where plan_code = 'essential';

update core.saas_plan_catalog
set display_name = 'PROFESSIONAL',
    description = 'Plano para clínicas e centros médicos especializados.',
    price_amount = 150000,
    commercial_status = 'active',
    max_users = 15, max_facilities = 2, max_devices = 10,
    max_concurrent_sessions = 15,
    backup_frequency_hours = 6, backup_retention_days = 30,
    support_level = 'priority', sort_order = 20,
    updated_at = now()
where plan_code = 'professional';

update core.saas_plan_catalog
set display_name = 'BUSINESS',
    description = 'Plano integrado para hospitais e instituições de média dimensão.',
    price_amount = 300000,
    commercial_status = 'active',
    max_users = 40, max_facilities = 5, max_devices = 30,
    max_concurrent_sessions = 40,
    backup_frequency_hours = 6, backup_retention_days = 30,
    support_level = 'priority', sort_order = 30,
    updated_at = now()
where plan_code = 'institutional';

insert into core.saas_plan_catalog (
  plan_code, display_name, description, price_amount, currency_code,
  billing_period, commercial_status, included_modules, max_users,
  max_facilities, max_devices, max_concurrent_sessions,
  backup_frequency_hours, backup_retention_days, support_level, sort_order
) values (
  'enterprise', 'ENTERPRISE',
  'Plano para grupos hospitalares, redes de clínicas e grandes instituições.',
  600000, 'AOA', 'monthly', 'active',
  array['outpatient','patients','reception','finance','accounting','staff','security','intelligence','multi_facility_management'],
  null, null, null, null, 1, 365, 'dedicated', 40
)
on conflict (plan_code) do update set
  display_name = excluded.display_name,
  description = excluded.description,
  price_amount = excluded.price_amount,
  currency_code = excluded.currency_code,
  billing_period = excluded.billing_period,
  commercial_status = excluded.commercial_status,
  included_modules = excluded.included_modules,
  max_users = excluded.max_users,
  max_facilities = excluded.max_facilities,
  max_devices = excluded.max_devices,
  max_concurrent_sessions = excluded.max_concurrent_sessions,
  backup_frequency_hours = excluded.backup_frequency_hours,
  backup_retention_days = excluded.backup_retention_days,
  support_level = excluded.support_level,
  sort_order = excluded.sort_order,
  updated_at = now();

create table if not exists core.saas_module_catalog (
  module_code text primary key,
  display_name text not null,
  description text not null default '',
  price_amount numeric(14,2) not null check (price_amount >= 0),
  currency_code text not null default 'AOA',
  billing_period text not null default 'monthly' check (billing_period in ('monthly','annual','custom')),
  is_active boolean not null default true,
  sort_order integer not null default 100,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table core.saas_module_catalog enable row level security;
drop policy if exists saas_module_catalog_authenticated_read on core.saas_module_catalog;
create policy saas_module_catalog_authenticated_read
  on core.saas_module_catalog for select to authenticated using (true);
revoke all on core.saas_module_catalog from anon;
grant select on core.saas_module_catalog to authenticated;
grant select on core.saas_module_catalog to service_role;

insert into core.saas_module_catalog
  (module_code, display_name, description, price_amount, currency_code, billing_period, sort_order)
values
 ('corporate_management','Gestão Corporativa','Organizações, governação e administração institucional.',20000,'AOA','monthly',10),
 ('patient_management','Gestão de Utentes','Registo, identificação e percurso administrativo dos utentes.',20000,'AOA','monthly',20),
 ('clinical_management','Gestão Clínica','Processos clínicos, consultas, diagnósticos e tratamentos.',35000,'AOA','monthly',30),
 ('hospital_operations','Operações Hospitalares','Urgência, internamento, enfermagem e bloco operatório.',35000,'AOA','monthly',40),
 ('diagnostics','Diagnóstico e Laboratório','Laboratório, imagiologia e resultados diagnósticos.',30000,'AOA','monthly',50),
 ('financial_management','Contabilidade e Finanças','Faturação, tesouraria, contabilidade e controlo financeiro.',35000,'AOA','monthly',60),
 ('enterprise_operations','Operações Empresariais','Compras, stocks, farmácia e gestão de recursos.',30000,'AOA','monthly',70),
 ('intelligence_compliance','Inteligência e Compliance','Indicadores, auditoria, controlo e conformidade.',25000,'AOA','monthly',80)
on conflict (module_code) do update set
  display_name = excluded.display_name,
  description = excluded.description,
  price_amount = excluded.price_amount,
  currency_code = excluded.currency_code,
  billing_period = excluded.billing_period,
  is_active = true,
  sort_order = excluded.sort_order,
  updated_at = now();
