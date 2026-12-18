-- Public hospital budget execution foundation.
-- Reconstructed from the live Supabase catalog for migration reproducibility.
-- Requires the NOVA core foundation (core.organizations, core.facilities, auth.users,
-- core.has_org_permission and core.permissions) to be installed first.

create schema if not exists budget;
grant usage on schema budget to authenticated;

create table if not exists budget.funding_sources (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id),
  source_code text not null,
  source_name text not null,
  source_type text not null check (source_type in ('state_budget','own_revenue','insurance','donor','loan','other')),
  granting_entity text,
  legal_reference text,
  active boolean not null default true,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  unique (organization_id, id),
  unique (organization_id, source_code)
);

create table if not exists budget.programs (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id),
  fiscal_year integer not null check (fiscal_year between 2000 and 2200),
  program_code text not null,
  program_name text not null,
  functional_classification text,
  economic_classification text,
  cost_center_code text,
  facility_id uuid references core.facilities(id),
  status text not null default 'draft' check (status in ('draft','approved','closed')),
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  unique (organization_id, id),
  unique (organization_id, fiscal_year, program_code)
);

create table if not exists budget.appropriations (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id),
  program_id uuid not null,
  funding_source_id uuid not null,
  appropriation_code text not null,
  description text not null,
  initial_amount numeric(18,2) not null check (initial_amount >= 0),
  revised_amount numeric(18,2) not null default 0 check (revised_amount >= 0),
  reserved_amount numeric(18,2) not null default 0 check (reserved_amount >= 0),
  committed_amount numeric(18,2) not null default 0 check (committed_amount >= 0),
  liquidated_amount numeric(18,2) not null default 0 check (liquidated_amount >= 0),
  paid_amount numeric(18,2) not null default 0 check (paid_amount >= 0),
  status text not null default 'draft' check (status in ('draft','submitted','approved','active','suspended','closed')),
  approved_by uuid references auth.users(id),
  approved_at timestamptz,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (reserved_amount <= (initial_amount + revised_amount)),
  check (committed_amount <= reserved_amount),
  check (liquidated_amount <= committed_amount),
  check (paid_amount <= liquidated_amount),
  unique (organization_id, id),
  unique (organization_id, appropriation_code),
  foreign key (organization_id, program_id) references budget.programs(organization_id, id),
  foreign key (organization_id, funding_source_id) references budget.funding_sources(organization_id, id)
);

create table if not exists budget.commitments (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id),
  appropriation_id uuid not null,
  commitment_number text not null,
  commitment_type text not null default 'cabimentacao' check (commitment_type in ('cabimentacao','contract','purchase_order','payroll','other')),
  beneficiary_name text,
  beneficiary_tax_id text,
  procurement_reference text,
  description text not null,
  amount numeric(18,2) not null check (amount > 0),
  commitment_date date not null default current_date,
  status text not null default 'draft' check (status in ('draft','submitted','approved','reserved','partially_liquidated','liquidated','cancelled')),
  approved_by uuid references auth.users(id),
  approved_at timestamptz,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  unique (organization_id, id),
  unique (organization_id, commitment_number),
  foreign key (organization_id, appropriation_id) references budget.appropriations(organization_id, id)
);

create table if not exists budget.expenditures (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id),
  commitment_id uuid not null,
  expenditure_number text not null,
  expenditure_type text not null check (expenditure_type in ('goods','services','payroll','utilities','maintenance','capital','other')),
  document_reference text,
  supplier_invoice_reference text,
  description text not null,
  gross_amount numeric(18,2) not null check (gross_amount > 0),
  expenditure_date date not null default current_date,
  status text not null default 'draft' check (status in ('draft','submitted','verified','liquidated','paid','rejected','cancelled')),
  verified_by uuid references auth.users(id),
  verified_at timestamptz,
  liquidated_by uuid references auth.users(id),
  liquidated_at timestamptz,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  unique (organization_id, id),
  unique (organization_id, expenditure_number),
  foreign key (organization_id, commitment_id) references budget.commitments(organization_id, id)
);

create index if not exists budget_programs_org_year_idx on budget.programs(organization_id, fiscal_year);
create index if not exists budget_appropriations_org_status_idx on budget.appropriations(organization_id, status);
create index if not exists budget_commitments_org_date_idx on budget.commitments(organization_id, commitment_date);
create index if not exists budget_expenditures_org_date_idx on budget.expenditures(organization_id, expenditure_date);

alter table budget.funding_sources enable row level security;
alter table budget.funding_sources force row level security;
alter table budget.programs enable row level security;
alter table budget.programs force row level security;
alter table budget.appropriations enable row level security;
alter table budget.appropriations force row level security;
alter table budget.commitments enable row level security;
alter table budget.commitments force row level security;
alter table budget.expenditures enable row level security;
alter table budget.expenditures force row level security;

drop policy if exists budget_funding_sources_read on budget.funding_sources;
create policy budget_funding_sources_read on budget.funding_sources for select to authenticated
using (core.has_org_permission(organization_id,'accounting.read') or core.has_org_permission(organization_id,'accounting.manage'));
drop policy if exists budget_funding_sources_insert on budget.funding_sources;
create policy budget_funding_sources_insert on budget.funding_sources for insert to authenticated
with check (core.has_org_permission(organization_id,'accounting.manage') and created_by=(select auth.uid()));
drop policy if exists budget_funding_sources_update on budget.funding_sources;
create policy budget_funding_sources_update on budget.funding_sources for update to authenticated
using (core.has_org_permission(organization_id,'accounting.manage'))
with check (core.has_org_permission(organization_id,'accounting.manage'));

drop policy if exists budget_programs_read on budget.programs;
create policy budget_programs_read on budget.programs for select to authenticated
using (core.has_org_permission(organization_id,'accounting.read') or core.has_org_permission(organization_id,'accounting.manage'));
drop policy if exists budget_programs_insert on budget.programs;
create policy budget_programs_insert on budget.programs for insert to authenticated
with check (core.has_org_permission(organization_id,'accounting.manage') and created_by=(select auth.uid()));
drop policy if exists budget_programs_update on budget.programs;
create policy budget_programs_update on budget.programs for update to authenticated
using (core.has_org_permission(organization_id,'accounting.manage'))
with check (core.has_org_permission(organization_id,'accounting.manage'));

drop policy if exists budget_appropriations_read on budget.appropriations;
create policy budget_appropriations_read on budget.appropriations for select to authenticated
using (core.has_org_permission(organization_id,'accounting.read') or core.has_org_permission(organization_id,'accounting.manage'));
drop policy if exists budget_appropriations_insert on budget.appropriations;
create policy budget_appropriations_insert on budget.appropriations for insert to authenticated
with check (core.has_org_permission(organization_id,'accounting.manage') and created_by=(select auth.uid()));
drop policy if exists budget_appropriations_update on budget.appropriations;
create policy budget_appropriations_update on budget.appropriations for update to authenticated
using (core.has_org_permission(organization_id,'accounting.manage'))
with check (core.has_org_permission(organization_id,'accounting.manage'));

drop policy if exists budget_commitments_read on budget.commitments;
create policy budget_commitments_read on budget.commitments for select to authenticated
using (core.has_org_permission(organization_id,'accounting.read') or core.has_org_permission(organization_id,'accounting.manage'));
drop policy if exists budget_commitments_insert on budget.commitments;
create policy budget_commitments_insert on budget.commitments for insert to authenticated
with check (core.has_org_permission(organization_id,'accounting.manage') and created_by=(select auth.uid()));
drop policy if exists budget_commitments_update on budget.commitments;
create policy budget_commitments_update on budget.commitments for update to authenticated
using (core.has_org_permission(organization_id,'accounting.manage'))
with check (core.has_org_permission(organization_id,'accounting.manage'));

drop policy if exists budget_expenditures_read on budget.expenditures;
create policy budget_expenditures_read on budget.expenditures for select to authenticated
using (core.has_org_permission(organization_id,'accounting.read') or core.has_org_permission(organization_id,'accounting.manage'));
drop policy if exists budget_expenditures_insert on budget.expenditures;
create policy budget_expenditures_insert on budget.expenditures for insert to authenticated
with check (core.has_org_permission(organization_id,'accounting.manage') and created_by=(select auth.uid()));
drop policy if exists budget_expenditures_update on budget.expenditures;
create policy budget_expenditures_update on budget.expenditures for update to authenticated
using (core.has_org_permission(organization_id,'accounting.manage'))
with check (core.has_org_permission(organization_id,'accounting.manage'));

grant select, insert, update on budget.funding_sources, budget.programs, budget.appropriations, budget.commitments, budget.expenditures to authenticated;
