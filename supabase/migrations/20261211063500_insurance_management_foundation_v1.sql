-- NOVA HOSPITAL ERP
-- Insurance management foundation v1
-- Applied to Supabase project kpeoczaqxucumgunfweq.
-- Tenant isolation: organization_id + FORCE RLS + organization permissions.
create schema if not exists insurance;

create table if not exists insurance.insurers (
 id uuid primary key default gen_random_uuid(), organization_id uuid not null references core.organizations(id) on delete restrict,
 insurer_code text not null, legal_name text not null, tax_id text, contact_name text, contact_email text, contact_phone text,
 billing_address jsonb not null default '{}'::jsonb, active boolean not null default true, created_by uuid,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 unique (organization_id, insurer_code), unique (organization_id, id)
);
create table if not exists insurance.agreements (
 id uuid primary key default gen_random_uuid(), organization_id uuid not null references core.organizations(id) on delete restrict,
 insurer_id uuid not null, agreement_number text not null, agreement_name text not null, starts_on date not null, ends_on date,
 currency_code text not null default 'AOA', default_coverage_percent numeric(5,2) not null default 0,
 payment_terms_days integer not null default 30, status text not null default 'draft', tariff_reference text, notes text,
 created_by uuid, created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 unique (organization_id, agreement_number), unique (organization_id, id),
 foreign key (organization_id, insurer_id) references insurance.insurers(organization_id,id) on delete restrict,
 check (ends_on is null or ends_on >= starts_on), check (default_coverage_percent between 0 and 100),
 check (payment_terms_days between 0 and 3650), check (status in ('draft','active','suspended','expired','terminated'))
);
create table if not exists insurance.patient_coverages (
 id uuid primary key default gen_random_uuid(), organization_id uuid not null references core.organizations(id) on delete restrict,
 patient_id uuid not null, agreement_id uuid not null, policy_number text not null, beneficiary_number text,
 principal_member_name text, relationship_to_member text, starts_on date not null, ends_on date,
 coverage_percent numeric(5,2), annual_limit numeric(18,2), currency_code text not null default 'AOA',
 status text not null default 'active', verification_reference text, verified_at timestamptz, verified_by uuid,
 notes text, created_by uuid, created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 unique (organization_id, id), foreign key (organization_id, agreement_id) references insurance.agreements(organization_id,id) on delete restrict,
 unique (organization_id, agreement_id, policy_number), check (ends_on is null or ends_on >= starts_on),
 check (coverage_percent is null or coverage_percent between 0 and 100), check (annual_limit is null or annual_limit >= 0),
 check (status in ('pending_verification','active','suspended','expired','cancelled'))
);
create table if not exists insurance.preauthorizations (
 id uuid primary key default gen_random_uuid(), organization_id uuid not null references core.organizations(id) on delete restrict,
 insurer_id uuid not null, agreement_id uuid not null, coverage_id uuid, patient_id uuid not null, invoice_id uuid,
 authorization_number text, requested_at timestamptz not null default now(), service_date date not null default current_date,
 requested_amount numeric(18,2) not null, approved_amount numeric(18,2), currency_code text not null default 'AOA',
 status text not null default 'pending', clinical_justification text, insurer_response text, valid_until date,
 requested_by uuid, decided_by uuid, decided_at timestamptz, created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(), unique (organization_id, id),
 foreign key (organization_id, insurer_id) references insurance.insurers(organization_id,id) on delete restrict,
 foreign key (organization_id, agreement_id) references insurance.agreements(organization_id,id) on delete restrict,
 foreign key (organization_id, coverage_id) references insurance.patient_coverages(organization_id,id) on delete restrict,
 check (requested_amount > 0), check (approved_amount is null or (approved_amount >= 0 and approved_amount <= requested_amount)),
 check (status in ('pending','approved','partially_approved','rejected','cancelled','expired'))
);
create table if not exists insurance.claims (
 id uuid primary key default gen_random_uuid(), organization_id uuid not null references core.organizations(id) on delete restrict,
 insurer_id uuid not null, agreement_id uuid not null, coverage_id uuid, patient_id uuid not null, invoice_id uuid,
 preauthorization_id uuid, claim_number text not null, service_date date not null, submitted_at timestamptz,
 claimed_amount numeric(18,2) not null, approved_amount numeric(18,2), rejected_amount numeric(18,2) not null default 0,
 currency_code text not null default 'AOA', status text not null default 'draft', insurer_claim_reference text,
 rejection_reason text, due_date date, created_by uuid, reviewed_by uuid, reviewed_at timestamptz,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 unique (organization_id, id), unique (organization_id, claim_number),
 foreign key (organization_id, insurer_id) references insurance.insurers(organization_id,id) on delete restrict,
 foreign key (organization_id, agreement_id) references insurance.agreements(organization_id,id) on delete restrict,
 foreign key (organization_id, coverage_id) references insurance.patient_coverages(organization_id,id) on delete restrict,
 foreign key (organization_id, preauthorization_id) references insurance.preauthorizations(organization_id,id) on delete restrict,
 check (claimed_amount > 0), check (approved_amount is null or approved_amount between 0 and claimed_amount),
 check (rejected_amount >= 0 and rejected_amount <= claimed_amount),
 check (status in ('draft','submitted','under_review','approved','partially_approved','rejected','partially_paid','paid','cancelled'))
);
create table if not exists insurance.claim_items (
 id uuid primary key default gen_random_uuid(), organization_id uuid not null references core.organizations(id) on delete restrict,
 claim_id uuid not null, invoice_item_id uuid, service_code text, service_description text not null,
 quantity numeric(12,3) not null default 1, claimed_amount numeric(18,2) not null, approved_amount numeric(18,2),
 rejection_reason text, created_at timestamptz not null default now(),
 foreign key (organization_id, claim_id) references insurance.claims(organization_id,id) on delete restrict,
 check (quantity > 0), check (claimed_amount > 0),
 check (approved_amount is null or approved_amount between 0 and claimed_amount)
);
create table if not exists insurance.remittances (
 id uuid primary key default gen_random_uuid(), organization_id uuid not null references core.organizations(id) on delete restrict,
 insurer_id uuid not null, remittance_reference text not null, remittance_date date not null,
 currency_code text not null default 'AOA', gross_amount numeric(18,2) not null,
 deductions_amount numeric(18,2) not null default 0, net_amount numeric(18,2) not null, bank_reference text,
 status text not null default 'draft', received_at timestamptz, created_by uuid, confirmed_by uuid, confirmed_at timestamptz,
 created_at timestamptz not null default now(), unique (organization_id, id),
 unique (organization_id, insurer_id, remittance_reference),
 foreign key (organization_id, insurer_id) references insurance.insurers(organization_id,id) on delete restrict,
 check (gross_amount > 0), check (deductions_amount >= 0 and deductions_amount <= gross_amount),
 check (net_amount = gross_amount - deductions_amount), check (status in ('draft','received','reconciled','disputed','cancelled'))
);
create table if not exists insurance.remittance_items (
 id uuid primary key default gen_random_uuid(), organization_id uuid not null references core.organizations(id) on delete restrict,
 remittance_id uuid not null, claim_id uuid not null, allocated_amount numeric(18,2) not null,
 created_at timestamptz not null default now(),
 foreign key (organization_id, remittance_id) references insurance.remittances(organization_id,id) on delete restrict,
 foreign key (organization_id, claim_id) references insurance.claims(organization_id,id) on delete restrict,
 unique (organization_id, remittance_id, claim_id), check (allocated_amount > 0)
);
create table if not exists insurance.workflow_events (
 id uuid primary key default gen_random_uuid(), organization_id uuid not null references core.organizations(id) on delete restrict,
 entity_type text not null, entity_id uuid not null, event_type text not null, from_status text, to_status text,
 actor_user_id uuid, event_data jsonb not null default '{}'::jsonb, occurred_at timestamptz not null default now()
);

create index if not exists insurance_agreements_insurer_status_idx on insurance.agreements(organization_id,insurer_id,status);
create index if not exists insurance_coverages_patient_status_idx on insurance.patient_coverages(organization_id,patient_id,status);
create index if not exists insurance_preauth_patient_status_idx on insurance.preauthorizations(organization_id,patient_id,status,requested_at desc);
create index if not exists insurance_claims_insurer_status_idx on insurance.claims(organization_id,insurer_id,status,service_date);
create index if not exists insurance_claims_patient_idx on insurance.claims(organization_id,patient_id,service_date desc);
create index if not exists insurance_remittances_insurer_date_idx on insurance.remittances(organization_id,insurer_id,remittance_date desc);
create index if not exists insurance_remittance_items_claim_idx on insurance.remittance_items(organization_id,claim_id);

do $$
declare t text;
begin
 foreach t in array array['insurers','agreements','patient_coverages','preauthorizations','claims','claim_items','remittances','remittance_items','workflow_events'] loop
  execute format('alter table insurance.%I enable row level security',t);
  execute format('alter table insurance.%I force row level security',t);
  execute format('drop policy if exists insurance_read on insurance.%I',t);
  execute format('create policy insurance_read on insurance.%I for select to authenticated using (core.has_org_permission(organization_id,''insurance.read'') or core.has_org_permission(organization_id,''insurance.manage''))',t);
 end loop;
end $$;
drop policy if exists insurance_insurers_manage on insurance.insurers;
create policy insurance_insurers_manage on insurance.insurers for all to authenticated using (core.has_org_permission(organization_id,'insurance.manage')) with check (core.has_org_permission(organization_id,'insurance.manage'));
drop policy if exists insurance_agreements_manage on insurance.agreements;
create policy insurance_agreements_manage on insurance.agreements for all to authenticated using (core.has_org_permission(organization_id,'insurance.manage')) with check (core.has_org_permission(organization_id,'insurance.manage'));
drop policy if exists insurance_coverages_manage on insurance.patient_coverages;
create policy insurance_coverages_manage on insurance.patient_coverages for all to authenticated using (core.has_org_permission(organization_id,'insurance.manage')) with check (core.has_org_permission(organization_id,'insurance.manage'));
drop policy if exists insurance_preauthorizations_manage on insurance.preauthorizations;
create policy insurance_preauthorizations_manage on insurance.preauthorizations for all to authenticated using (core.has_org_permission(organization_id,'insurance.manage') or core.has_org_permission(organization_id,'insurance.claims.manage')) with check (core.has_org_permission(organization_id,'insurance.manage') or core.has_org_permission(organization_id,'insurance.claims.manage'));
drop policy if exists insurance_claims_manage on insurance.claims;
create policy insurance_claims_manage on insurance.claims for all to authenticated using (core.has_org_permission(organization_id,'insurance.manage') or core.has_org_permission(organization_id,'insurance.claims.manage')) with check (core.has_org_permission(organization_id,'insurance.manage') or core.has_org_permission(organization_id,'insurance.claims.manage'));
drop policy if exists insurance_claim_items_manage on insurance.claim_items;
create policy insurance_claim_items_manage on insurance.claim_items for all to authenticated using (core.has_org_permission(organization_id,'insurance.manage') or core.has_org_permission(organization_id,'insurance.claims.manage')) with check (core.has_org_permission(organization_id,'insurance.manage') or core.has_org_permission(organization_id,'insurance.claims.manage'));
drop policy if exists insurance_remittances_manage on insurance.remittances;
create policy insurance_remittances_manage on insurance.remittances for all to authenticated using (core.has_org_permission(organization_id,'insurance.manage') or core.has_org_permission(organization_id,'insurance.remittances.manage')) with check (core.has_org_permission(organization_id,'insurance.manage') or core.has_org_permission(organization_id,'insurance.remittances.manage'));
drop policy if exists insurance_remittance_items_manage on insurance.remittance_items;
create policy insurance_remittance_items_manage on insurance.remittance_items for all to authenticated using (core.has_org_permission(organization_id,'insurance.manage') or core.has_org_permission(organization_id,'insurance.remittances.manage')) with check (core.has_org_permission(organization_id,'insurance.manage') or core.has_org_permission(organization_id,'insurance.remittances.manage'));
drop policy if exists insurance_workflow_events_insert on insurance.workflow_events;
create policy insurance_workflow_events_insert on insurance.workflow_events for insert to authenticated with check (actor_user_id=(select auth.uid()) and (core.has_org_permission(organization_id,'insurance.manage') or core.has_org_permission(organization_id,'insurance.claims.manage') or core.has_org_permission(organization_id,'insurance.remittances.manage')));
grant usage on schema insurance to authenticated;
grant select, insert, update on all tables in schema insurance to authenticated;
grant insert on insurance.workflow_events to authenticated;

create or replace function insurance.workspace_internal(p_organization_id uuid)
returns jsonb language plpgsql security invoker set search_path = ''
as $$
declare v_result jsonb;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if not core.is_org_member(p_organization_id) then raise exception 'Organization access denied'; end if;
 if not (core.has_org_permission(p_organization_id,'insurance.read') or core.has_org_permission(p_organization_id,'insurance.manage')) then raise exception 'Insurance read permission required'; end if;
 select jsonb_build_object(
  'insurers',jsonb_build_object('total',(select count(*) from insurance.insurers i where i.organization_id=p_organization_id),'active',(select count(*) from insurance.insurers i where i.organization_id=p_organization_id and i.active)),
  'agreements',jsonb_build_object('total',(select count(*) from insurance.agreements a where a.organization_id=p_organization_id),'active',(select count(*) from insurance.agreements a where a.organization_id=p_organization_id and a.status='active')),
  'coverages',jsonb_build_object('active',(select count(*) from insurance.patient_coverages c where c.organization_id=p_organization_id and c.status='active'),'pending_verification',(select count(*) from insurance.patient_coverages c where c.organization_id=p_organization_id and c.status='pending_verification')),
  'preauthorizations',jsonb_build_object('pending',(select count(*) from insurance.preauthorizations p where p.organization_id=p_organization_id and p.status='pending'),'approved',(select count(*) from insurance.preauthorizations p where p.organization_id=p_organization_id and p.status in ('approved','partially_approved')),'rejected',(select count(*) from insurance.preauthorizations p where p.organization_id=p_organization_id and p.status='rejected')),
  'claims',jsonb_build_object('draft',(select count(*) from insurance.claims c where c.organization_id=p_organization_id and c.status='draft'),'submitted',(select count(*) from insurance.claims c where c.organization_id=p_organization_id and c.status in ('submitted','under_review')),'approved',(select count(*) from insurance.claims c where c.organization_id=p_organization_id and c.status in ('approved','partially_approved')),'outstanding_amount',(select coalesce(sum(c.claimed_amount-coalesce(c.approved_amount,0)),0) from insurance.claims c where c.organization_id=p_organization_id and c.status in ('submitted','under_review','approved','partially_approved','partially_paid'))),
  'remittances',jsonb_build_object('draft',(select count(*) from insurance.remittances r where r.organization_id=p_organization_id and r.status='draft'),'received',(select count(*) from insurance.remittances r where r.organization_id=p_organization_id and r.status='received'),'reconciled',(select count(*) from insurance.remittances r where r.organization_id=p_organization_id and r.status='reconciled'),'net_received',(select coalesce(sum(r.net_amount),0) from insurance.remittances r where r.organization_id=p_organization_id and r.status in ('received','reconciled'))),
  'read_only',true
 ) into v_result;
 return v_result;
end;
$$;
revoke all on function insurance.workspace_internal(uuid) from public;
grant execute on function insurance.workspace_internal(uuid) to authenticated;
