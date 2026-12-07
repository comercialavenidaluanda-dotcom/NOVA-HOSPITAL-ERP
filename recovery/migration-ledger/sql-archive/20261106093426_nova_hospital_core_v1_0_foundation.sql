
begin;

create schema if not exists core;
create schema if not exists audit;
create schema if not exists patient;
create schema if not exists clinical;
create schema if not exists hospital;
create schema if not exists diagnostics;
create schema if not exists pharmacy;
create schema if not exists finance;

revoke all on schema core, audit, patient, clinical, hospital, diagnostics, pharmacy, finance from public, anon, authenticated;
grant usage on schema core, audit to authenticated;
grant usage on schema core, audit, patient, clinical, hospital, diagnostics, pharmacy, finance to service_role;

create table core.organizations (
  id uuid primary key default gen_random_uuid(),
  legal_name text not null,
  display_name text not null,
  slug text not null unique,
  country_code char(2) not null default 'AO',
  default_currency char(3) not null default 'AOA',
  default_locale text not null default 'pt-AO',
  default_timezone text not null default 'Africa/Luanda',
  status text not null default 'active' check (status in ('active','suspended','archived')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  created_by uuid references auth.users(id) on delete set null
);

create table core.hospital_groups (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id) on delete restrict,
  name text not null,
  legal_identifier text,
  status text not null default 'active' check (status in ('active','inactive','archived')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, organization_id),
  unique (organization_id, name)
);

create table core.facilities (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id) on delete restrict,
  hospital_group_id uuid,
  name text not null,
  facility_code text,
  facility_type text not null default 'hospital' check (facility_type in ('hospital','clinic','medical_center','diagnostic_center','specialty_center','other')),
  country_code char(2) not null default 'AO',
  address jsonb not null default '{}'::jsonb,
  timezone text not null default 'Africa/Luanda',
  status text not null default 'active' check (status in ('active','inactive','suspended','archived')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  created_by uuid references auth.users(id) on delete set null,
  unique (id, organization_id),
  unique (organization_id, facility_code),
  foreign key (hospital_group_id, organization_id) references core.hospital_groups(id, organization_id) on delete restrict
);

create table core.departments (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id) on delete restrict,
  facility_id uuid not null,
  name text not null,
  department_code text,
  department_type text,
  status text not null default 'active' check (status in ('active','inactive','archived')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, organization_id),
  unique (facility_id, name),
  foreign key (facility_id, organization_id) references core.facilities(id, organization_id) on delete restrict
);

create table core.user_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  preferred_name text,
  phone_e164 text,
  locale text not null default 'pt-AO',
  status text not null default 'active' check (status in ('active','suspended','disabled')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table core.permissions (
  id uuid primary key default gen_random_uuid(),
  permission_code text not null unique,
  description text not null,
  domain text not null,
  created_at timestamptz not null default now()
);

create table core.roles (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id) on delete restrict,
  role_key text not null,
  display_name text not null,
  description text,
  is_system boolean not null default false,
  status text not null default 'active' check (status in ('active','inactive')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, organization_id),
  unique (organization_id, role_key)
);

create table core.role_permissions (
  role_id uuid not null references core.roles(id) on delete cascade,
  permission_id uuid not null references core.permissions(id) on delete restrict,
  created_at timestamptz not null default now(),
  primary key (role_id, permission_id)
);

create table core.organization_memberships (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id) on delete restrict,
  user_id uuid not null references auth.users(id) on delete cascade,
  role_id uuid not null,
  membership_status text not null default 'active' check (membership_status in ('invited','active','suspended','revoked')),
  invited_at timestamptz,
  activated_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (organization_id, user_id),
  unique (id, organization_id),
  foreign key (role_id, organization_id) references core.roles(id, organization_id) on delete restrict
);

create table core.user_facilities (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  user_id uuid not null references auth.users(id) on delete cascade,
  facility_id uuid not null,
  access_level text not null default 'assigned' check (access_level in ('assigned','administrator')),
  created_at timestamptz not null default now(),
  unique (organization_id, user_id, facility_id),
  foreign key (organization_id, user_id) references core.organization_memberships(organization_id, user_id) on delete cascade,
  foreign key (facility_id, organization_id) references core.facilities(id, organization_id) on delete restrict
);

create table core.user_departments (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  user_id uuid not null references auth.users(id) on delete cascade,
  department_id uuid not null,
  created_at timestamptz not null default now(),
  unique (organization_id, user_id, department_id),
  foreign key (organization_id, user_id) references core.organization_memberships(organization_id, user_id) on delete cascade,
  foreign key (department_id, organization_id) references core.departments(id, organization_id) on delete restrict
);

create table audit.audit_events (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id) on delete restrict,
  facility_id uuid,
  actor_user_id uuid references auth.users(id) on delete set null,
  event_type text not null,
  action text not null,
  resource_type text not null,
  resource_id uuid,
  purpose text,
  reason text,
  metadata jsonb not null default '{}'::jsonb,
  occurred_at timestamptz not null default now(),
  request_id text,
  foreign key (facility_id, organization_id) references core.facilities(id, organization_id) on delete restrict
);

create index idx_hospital_groups_org on core.hospital_groups(organization_id);
create index idx_facilities_org_status on core.facilities(organization_id, status);
create index idx_facilities_group on core.facilities(hospital_group_id);
create index idx_departments_facility on core.departments(facility_id);
create index idx_memberships_user_status on core.organization_memberships(user_id, membership_status);
create index idx_memberships_org_status on core.organization_memberships(organization_id, membership_status);
create index idx_user_facilities_user on core.user_facilities(user_id, organization_id);
create index idx_user_departments_user on core.user_departments(user_id, organization_id);
create index idx_audit_org_time on audit.audit_events(organization_id, occurred_at desc);
create index idx_audit_actor_time on audit.audit_events(actor_user_id, occurred_at desc);
create index idx_audit_resource on audit.audit_events(resource_type, resource_id);

create or replace function core.set_updated_at()
returns trigger
language plpgsql
set search_path = pg_catalog
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

do $$
declare t text;
begin
  foreach t in array array[
    'organizations','hospital_groups','facilities','departments','user_profiles','roles','organization_memberships'
  ] loop
    execute format('create trigger %I before update on core.%I for each row execute function core.set_updated_at()', 'trg_'||t||'_updated_at', t);
  end loop;
end;
$$;

create or replace function core.is_org_member(p_organization_id uuid)
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, core
as $$
  select exists (
    select 1
    from core.organization_memberships m
    join core.user_profiles p on p.user_id = m.user_id and p.status = 'active'
    where m.organization_id = p_organization_id
      and m.user_id = auth.uid()
      and m.membership_status = 'active'
  );
$$;

create or replace function core.has_org_permission(p_organization_id uuid, p_permission_code text)
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, core
as $$
  select exists (
    select 1
    from core.organization_memberships m
    join core.user_profiles p on p.user_id = m.user_id and p.status = 'active'
    join core.role_permissions rp on rp.role_id = m.role_id
    join core.permissions perm on perm.id = rp.permission_id
    where m.organization_id = p_organization_id
      and m.user_id = auth.uid()
      and m.membership_status = 'active'
      and perm.permission_code = p_permission_code
  );
$$;

revoke all on function core.set_updated_at() from public, anon, authenticated;
revoke all on function core.is_org_member(uuid) from public, anon;
revoke all on function core.has_org_permission(uuid,text) from public, anon;
grant execute on function core.is_org_member(uuid) to authenticated;
grant execute on function core.has_org_permission(uuid,text) to authenticated;

insert into core.permissions(permission_code, description, domain) values
 ('org.read','Read organization profile','core'),
 ('org.manage','Manage organization settings','core'),
 ('groups.read','Read hospital groups','core'),
 ('groups.manage','Manage hospital groups','core'),
 ('facilities.read','Read hospitals and clinics','core'),
 ('facilities.manage','Manage hospitals and clinics','core'),
 ('departments.read','Read departments','core'),
 ('departments.manage','Manage departments','core'),
 ('users.read','Read organization users','core'),
 ('users.manage','Invite, suspend and manage organization users','core'),
 ('roles.read','Read roles and permissions','core'),
 ('roles.manage','Manage roles and permission assignments','core'),
 ('audit.read','Read administrative audit events','audit')
on conflict (permission_code) do nothing;

create or replace function core.provision_organization(
  p_legal_name text,
  p_display_name text,
  p_slug text,
  p_owner_user_id uuid,
  p_country_code char(2) default 'AO',
  p_currency char(3) default 'AOA',
  p_timezone text default 'Africa/Luanda'
)
returns uuid
language plpgsql
security definer
set search_path = pg_catalog, core, auth
as $$
declare
  v_org_id uuid;
  v_role_id uuid;
begin
  if p_owner_user_id is null or not exists (select 1 from auth.users u where u.id = p_owner_user_id) then
    raise exception 'A valid existing Auth user is required';
  end if;
  if nullif(trim(p_legal_name), '') is null or nullif(trim(p_display_name), '') is null or nullif(trim(p_slug), '') is null then
    raise exception 'Organization legal name, display name and slug are required';
  end if;

  insert into core.organizations(legal_name,display_name,slug,country_code,default_currency,default_timezone,created_by)
  values (trim(p_legal_name),trim(p_display_name),lower(trim(p_slug)),p_country_code,p_currency,p_timezone,p_owner_user_id)
  returning id into v_org_id;

  insert into core.user_profiles(user_id,full_name,status)
  values (p_owner_user_id,trim(p_display_name),'active')
  on conflict (user_id) do nothing;

  insert into core.roles(organization_id,role_key,display_name,description,is_system)
  values (v_org_id,'group_owner','Group Owner','Initial organization owner role',true)
  returning id into v_role_id;

  insert into core.role_permissions(role_id,permission_id)
  select v_role_id,id from core.permissions;

  insert into core.organization_memberships(organization_id,user_id,role_id,membership_status,activated_at)
  values (v_org_id,p_owner_user_id,v_role_id,'active',now());

  insert into audit.audit_events(organization_id,actor_user_id,event_type,action,resource_type,resource_id,purpose)
  values (v_org_id,p_owner_user_id,'administrative','organization.provisioned','organization',v_org_id,'Initial organization provisioning');

  return v_org_id;
end;
$$;

revoke all on function core.provision_organization(text,text,text,uuid,char,char,text) from public, anon, authenticated;
grant execute on function core.provision_organization(text,text,text,uuid,char,char,text) to service_role;

alter table core.organizations enable row level security;
alter table core.hospital_groups enable row level security;
alter table core.facilities enable row level security;
alter table core.departments enable row level security;
alter table core.user_profiles enable row level security;
alter table core.permissions enable row level security;
alter table core.roles enable row level security;
alter table core.role_permissions enable row level security;
alter table core.organization_memberships enable row level security;
alter table core.user_facilities enable row level security;
alter table core.user_departments enable row level security;
alter table audit.audit_events enable row level security;

alter table core.organizations force row level security;
alter table core.hospital_groups force row level security;
alter table core.facilities force row level security;
alter table core.departments force row level security;
alter table core.user_profiles force row level security;
alter table core.permissions force row level security;
alter table core.roles force row level security;
alter table core.role_permissions force row level security;
alter table core.organization_memberships force row level security;
alter table core.user_facilities force row level security;
alter table core.user_departments force row level security;
alter table audit.audit_events force row level security;

create policy organizations_read_member on core.organizations for select to authenticated using (core.is_org_member(id));
create policy organizations_update_admin on core.organizations for update to authenticated using (core.has_org_permission(id,'org.manage')) with check (core.has_org_permission(id,'org.manage'));

create policy hospital_groups_read_member on core.hospital_groups for select to authenticated using (core.is_org_member(organization_id));
create policy hospital_groups_manage on core.hospital_groups for all to authenticated using (core.has_org_permission(organization_id,'groups.manage')) with check (core.has_org_permission(organization_id,'groups.manage'));

create policy facilities_read_member on core.facilities for select to authenticated using (core.is_org_member(organization_id));
create policy facilities_manage on core.facilities for all to authenticated using (core.has_org_permission(organization_id,'facilities.manage')) with check (core.has_org_permission(organization_id,'facilities.manage'));

create policy departments_read_member on core.departments for select to authenticated using (core.is_org_member(organization_id));
create policy departments_manage on core.departments for all to authenticated using (core.has_org_permission(organization_id,'departments.manage')) with check (core.has_org_permission(organization_id,'departments.manage'));

create policy profiles_read_self_or_admin on core.user_profiles for select to authenticated using (
  user_id = auth.uid() or exists (
    select 1 from core.organization_memberships m
    where m.user_id = core.user_profiles.user_id
      and core.has_org_permission(m.organization_id,'users.read')
  )
);
create policy profiles_update_self on core.user_profiles for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy permissions_read_authenticated on core.permissions for select to authenticated using (exists (
  select 1 from core.organization_memberships m where m.user_id = auth.uid() and m.membership_status = 'active'
));

create policy roles_read_member on core.roles for select to authenticated using (core.is_org_member(organization_id));
create policy roles_manage on core.roles for all to authenticated using (core.has_org_permission(organization_id,'roles.manage')) with check (core.has_org_permission(organization_id,'roles.manage'));

create policy role_permissions_read_member on core.role_permissions for select to authenticated using (
  exists (select 1 from core.roles r where r.id = role_permissions.role_id and core.is_org_member(r.organization_id))
);
create policy role_permissions_manage on core.role_permissions for all to authenticated using (
  exists (select 1 from core.roles r where r.id = role_permissions.role_id and core.has_org_permission(r.organization_id,'roles.manage'))
) with check (
  exists (select 1 from core.roles r where r.id = role_permissions.role_id and core.has_org_permission(r.organization_id,'roles.manage'))
);

create policy memberships_read_self_or_admin on core.organization_memberships for select to authenticated using (
  user_id = auth.uid() or core.has_org_permission(organization_id,'users.read')
);
create policy memberships_manage on core.organization_memberships for all to authenticated using (
  core.has_org_permission(organization_id,'users.manage')
) with check (
  core.has_org_permission(organization_id,'users.manage')
);

create policy user_facilities_read_self_or_admin on core.user_facilities for select to authenticated using (
  user_id = auth.uid() or core.has_org_permission(organization_id,'users.read')
);
create policy user_facilities_manage on core.user_facilities for all to authenticated using (
  core.has_org_permission(organization_id,'users.manage')
) with check (
  core.has_org_permission(organization_id,'users.manage')
);

create policy user_departments_read_self_or_admin on core.user_departments for select to authenticated using (
  user_id = auth.uid() or core.has_org_permission(organization_id,'users.read')
);
create policy user_departments_manage on core.user_departments for all to authenticated using (
  core.has_org_permission(organization_id,'users.manage')
) with check (
  core.has_org_permission(organization_id,'users.manage')
);

create policy audit_events_read_auditor on audit.audit_events for select to authenticated using (
  core.has_org_permission(organization_id,'audit.read')
);

grant select on core.organizations, core.hospital_groups, core.facilities, core.departments,
  core.user_profiles, core.permissions, core.roles, core.role_permissions,
  core.organization_memberships, core.user_facilities, core.user_departments to authenticated;
grant update on core.organizations, core.user_profiles to authenticated;
grant insert, update, delete on core.hospital_groups, core.facilities, core.departments,
  core.roles, core.role_permissions, core.organization_memberships, core.user_facilities, core.user_departments to authenticated;
grant select on audit.audit_events to authenticated;

commit;
