-- Public hospital budget workflow, receipts, adjustments and payment controls.
-- Depends on public_hospital_budget_execution_foundation_v1 and NOVA core.

create table if not exists budget.funding_receipts (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id),
  funding_source_id uuid not null,
  receipt_number text not null,
  receipt_date date not null default current_date,
  amount numeric(18,2) not null check (amount > 0),
  currency_code text not null default 'AOA',
  treasury_reference text,
  bank_reference text,
  bank_account_label text,
  description text,
  status text not null default 'registered' check (status in ('registered','confirmed','reversed')),
  confirmed_by uuid references auth.users(id),
  confirmed_at timestamptz,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  unique (organization_id, id),
  unique (organization_id, receipt_number),
  foreign key (organization_id, funding_source_id) references budget.funding_sources(organization_id, id)
);

create table if not exists budget.appropriation_adjustments (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id),
  appropriation_id uuid not null,
  adjustment_number text not null,
  adjustment_type text not null check (adjustment_type in ('reinforcement','reduction','transfer_in','transfer_out')),
  amount numeric(18,2) not null check (amount > 0),
  justification text not null,
  legal_reference text,
  status text not null default 'submitted' check (status in ('submitted','approved','rejected','cancelled')),
  requested_by uuid not null references auth.users(id),
  requested_at timestamptz not null default now(),
  decided_by uuid references auth.users(id),
  decided_at timestamptz,
  decision_note text,
  unique (organization_id, id),
  unique (organization_id, adjustment_number),
  foreign key (organization_id, appropriation_id) references budget.appropriations(organization_id, id)
);

create table if not exists budget.payment_orders (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id),
  expenditure_id uuid not null,
  payment_order_number text not null,
  amount numeric(18,2) not null check (amount > 0),
  payment_method text not null check (payment_method in ('bank_transfer','treasury_transfer','cheque','cash','other')),
  beneficiary_name text not null,
  beneficiary_account text,
  bank_name text,
  due_date date,
  status text not null default 'draft' check (status in ('draft','submitted','authorized','paid','rejected','cancelled')),
  payment_reference text,
  paid_at timestamptz,
  authorized_by uuid references auth.users(id),
  authorized_at timestamptz,
  paid_by uuid references auth.users(id),
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  unique (organization_id, id),
  unique (organization_id, payment_order_number),
  foreign key (organization_id, expenditure_id) references budget.expenditures(organization_id, id)
);

create table if not exists budget.workflow_events (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id),
  resource_type text not null check (resource_type in ('appropriation','commitment','expenditure','payment_order','funding_receipt','adjustment')),
  resource_id uuid not null,
  event_action text not null,
  from_status text,
  to_status text,
  actor_user_id uuid references auth.users(id),
  reason text,
  metadata jsonb not null default '{}'::jsonb,
  occurred_at timestamptz not null default now()
);

create index if not exists budget_funding_receipts_org_date_idx on budget.funding_receipts(organization_id, receipt_date);
create index if not exists budget_adjustments_org_status_idx on budget.appropriation_adjustments(organization_id, status);
create index if not exists budget_payment_orders_org_status_idx on budget.payment_orders(organization_id, status);
create index if not exists budget_workflow_events_resource_idx on budget.workflow_events(organization_id, resource_type, resource_id, occurred_at desc);

alter table budget.funding_receipts enable row level security;
alter table budget.funding_receipts force row level security;
alter table budget.appropriation_adjustments enable row level security;
alter table budget.appropriation_adjustments force row level security;
alter table budget.payment_orders enable row level security;
alter table budget.payment_orders force row level security;
alter table budget.workflow_events enable row level security;
alter table budget.workflow_events force row level security;

drop policy if exists budget_funding_receipts_read on budget.funding_receipts;
create policy budget_funding_receipts_read on budget.funding_receipts for select to authenticated
using (core.has_org_permission(organization_id,'accounting.read') or core.has_org_permission(organization_id,'accounting.manage'));
drop policy if exists budget_funding_receipts_insert on budget.funding_receipts;
create policy budget_funding_receipts_insert on budget.funding_receipts for insert to authenticated
with check (core.has_org_permission(organization_id,'accounting.manage') and created_by=(select auth.uid()));
drop policy if exists budget_funding_receipts_update on budget.funding_receipts;
create policy budget_funding_receipts_update on budget.funding_receipts for update to authenticated
using (core.has_org_permission(organization_id,'accounting.manage'))
with check (core.has_org_permission(organization_id,'accounting.manage'));

drop policy if exists budget_adjustments_read on budget.appropriation_adjustments;
create policy budget_adjustments_read on budget.appropriation_adjustments for select to authenticated
using (core.has_org_permission(organization_id,'accounting.read') or core.has_org_permission(organization_id,'accounting.manage'));
drop policy if exists budget_adjustments_insert on budget.appropriation_adjustments;
create policy budget_adjustments_insert on budget.appropriation_adjustments for insert to authenticated
with check (core.has_org_permission(organization_id,'accounting.manage') and requested_by=(select auth.uid()));
drop policy if exists budget_adjustments_update on budget.appropriation_adjustments;
create policy budget_adjustments_update on budget.appropriation_adjustments for update to authenticated
using (core.has_org_permission(organization_id,'accounting.manage'))
with check (core.has_org_permission(organization_id,'accounting.manage'));

drop policy if exists budget_payment_orders_read on budget.payment_orders;
create policy budget_payment_orders_read on budget.payment_orders for select to authenticated
using (core.has_org_permission(organization_id,'accounting.read') or core.has_org_permission(organization_id,'accounting.manage'));
drop policy if exists budget_payment_orders_insert on budget.payment_orders;
create policy budget_payment_orders_insert on budget.payment_orders for insert to authenticated
with check (core.has_org_permission(organization_id,'accounting.manage') and created_by=(select auth.uid()));
drop policy if exists budget_payment_orders_update on budget.payment_orders;
create policy budget_payment_orders_update on budget.payment_orders for update to authenticated
using (core.has_org_permission(organization_id,'accounting.manage'))
with check (core.has_org_permission(organization_id,'accounting.manage'));

drop policy if exists budget_workflow_events_read on budget.workflow_events;
create policy budget_workflow_events_read on budget.workflow_events for select to authenticated
using (core.has_org_permission(organization_id,'accounting.read') or core.has_org_permission(organization_id,'accounting.manage'));
drop policy if exists budget_workflow_events_insert on budget.workflow_events;
create policy budget_workflow_events_insert on budget.workflow_events for insert to authenticated
with check ((core.has_org_permission(organization_id,'accounting.manage') or core.has_org_permission(organization_id,'finance.manage')) and actor_user_id=(select auth.uid()));

create or replace function budget.prevent_workflow_event_mutation()
returns trigger
language plpgsql
set search_path = pg_catalog, budget
as $$
begin
  raise exception 'Registos de auditoria do fluxo orçamental são imutáveis';
end;
$$;

drop trigger if exists budget_workflow_events_immutable on budget.workflow_events;
create trigger budget_workflow_events_immutable
before update or delete on budget.workflow_events
for each row execute function budget.prevent_workflow_event_mutation();

grant select, insert, update on budget.funding_receipts, budget.appropriation_adjustments, budget.payment_orders, budget.workflow_events to authenticated;

insert into core.permissions (permission_code, description)
values
  ('budget.read','Consultar orçamento, fontes de financiamento e execução'),
  ('budget.manage','Gerir orçamento, cabimentações e execução financeira'),
  ('budget.approve','Aprovar dotações, cabimentações, liquidações e pagamentos'),
  ('budget.pay','Registar pagamentos e reconciliação bancária')
on conflict (permission_code) do update set description=excluded.description;
