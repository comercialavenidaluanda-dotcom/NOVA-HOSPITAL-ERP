
begin;

create table if not exists hospital.professionals (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id) on delete restrict,
  facility_id uuid not null,
  department_id uuid not null,
  user_id uuid not null references auth.users(id) on delete restrict,
  professional_code text not null,
  full_name text not null,
  professional_type text not null check (professional_type in ('physician','nurse','laboratory_technician','imaging_technician','pharmacist','midwife','psychologist','therapist','administrator','other')),
  specialty text,
  license_number text,
  license_issuer text,
  license_expires_on date,
  employment_type text not null default 'employee' check (employment_type in ('employee','contractor','visiting','intern')),
  status text not null default 'pending' check (status in ('pending','active','suspended','inactive')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  created_by uuid references auth.users(id) on delete set null,
  constraint professionals_facility_org_fk foreign key (facility_id,organization_id)
    references core.facilities(id,organization_id) on delete restrict,
  constraint professionals_department_org_fk foreign key (department_id,organization_id)
    references core.departments(id,organization_id) on delete restrict,
  constraint professionals_org_code_key unique (organization_id,professional_code),
  constraint professionals_org_user_key unique (organization_id,user_id)
);

create table if not exists hospital.services (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id) on delete restrict,
  facility_id uuid not null,
  department_id uuid not null,
  service_code text not null,
  name text not null,
  description text,
  service_category text not null check (service_category in ('consultation','emergency','inpatient','surgery','laboratory','imaging','pharmacy','maternity','therapy','other')),
  duration_minutes integer check (duration_minutes is null or duration_minutes between 1 and 1440),
  price_amount numeric(14,2) check (price_amount is null or price_amount >= 0),
  currency char(3) not null default 'AOA',
  requires_appointment boolean not null default true,
  status text not null default 'active' check (status in ('active','inactive','archived')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  created_by uuid references auth.users(id) on delete set null,
  constraint services_facility_org_fk foreign key (facility_id,organization_id)
    references core.facilities(id,organization_id) on delete restrict,
  constraint services_department_org_fk foreign key (department_id,organization_id)
    references core.departments(id,organization_id) on delete restrict,
  constraint services_org_code_key unique (organization_id,service_code)
);

create index if not exists professionals_org_facility_department_idx
  on hospital.professionals (organization_id,facility_id,department_id,status);
create index if not exists professionals_user_id_idx on hospital.professionals(user_id);
create index if not exists services_org_facility_department_status_idx
  on hospital.services (organization_id,facility_id,department_id,status);

alter table hospital.professionals enable row level security;
alter table hospital.professionals force row level security;
alter table hospital.services enable row level security;
alter table hospital.services force row level security;

insert into core.permissions(permission_code,description,domain)
values
 ('professionals.read','Read healthcare professionals','hospital'),
 ('professionals.manage','Create and manage healthcare professionals','hospital'),
 ('services.read','Read hospital service catalog','hospital'),
 ('services.manage','Create and manage hospital services','hospital')
on conflict(permission_code) do nothing;

insert into core.role_permissions(role_id,permission_id)
select r.id,p.id
from core.roles r
join core.organizations o on o.id=r.organization_id
cross join core.permissions p
where o.slug='nova-hospital-teste'
  and r.role_key='group_owner'
  and p.permission_code in ('professionals.read','professionals.manage','services.read','services.manage')
on conflict do nothing;

create or replace function core.has_facility_department_access(
  p_organization_id uuid,
  p_facility_id uuid,
  p_department_id uuid
) returns boolean
language sql stable security definer
set search_path to 'pg_catalog','core'
as $function$
  select exists (
    select 1
    from core.organization_memberships m
    join core.roles r on r.id=m.role_id and r.organization_id=m.organization_id
    where m.organization_id=p_organization_id
      and m.user_id=auth.uid()
      and m.membership_status='active'
      and (
        r.role_key='group_owner'
        or (
          exists (select 1 from core.user_facilities uf
                  where uf.organization_id=p_organization_id
                    and uf.user_id=auth.uid()
                    and uf.facility_id=p_facility_id)
          and exists (select 1 from core.user_departments ud
                      where ud.organization_id=p_organization_id
                        and ud.user_id=auth.uid()
                        and ud.department_id=p_department_id)
        )
      )
  );
$function$;

drop policy if exists professionals_read on hospital.professionals;
create policy professionals_read on hospital.professionals
for select to authenticated
using (
  user_id=auth.uid()
  or (
    core.is_org_member(organization_id)
    and core.has_org_permission(organization_id,'professionals.read')
    and core.has_facility_department_access(organization_id,facility_id,department_id)
  )
);

drop policy if exists professionals_manage on hospital.professionals;
create policy professionals_manage on hospital.professionals
for all to authenticated
using (
  core.has_org_permission(organization_id,'professionals.manage')
  and core.has_facility_department_access(organization_id,facility_id,department_id)
)
with check (
  core.has_org_permission(organization_id,'professionals.manage')
  and core.has_facility_department_access(organization_id,facility_id,department_id)
);

drop policy if exists services_read on hospital.services;
create policy services_read on hospital.services
for select to authenticated
using (
  core.is_org_member(organization_id)
  and core.has_org_permission(organization_id,'services.read')
  and core.has_facility_department_access(organization_id,facility_id,department_id)
);

drop policy if exists services_manage on hospital.services;
create policy services_manage on hospital.services
for all to authenticated
using (
  core.has_org_permission(organization_id,'services.manage')
  and core.has_facility_department_access(organization_id,facility_id,department_id)
)
with check (
  core.has_org_permission(organization_id,'services.manage')
  and core.has_facility_department_access(organization_id,facility_id,department_id)
);

grant usage on schema hospital to authenticated,service_role;
grant select,insert,update,delete on hospital.professionals,hospital.services to authenticated;
grant all on hospital.professionals,hospital.services to service_role;

commit;
