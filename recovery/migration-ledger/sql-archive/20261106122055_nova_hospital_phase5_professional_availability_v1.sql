
create table if not exists psychology.professional_availability (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id) on delete restrict,
  clinic_id uuid not null,
  professional_id uuid not null,
  weekday smallint not null check (weekday between 0 and 6),
  starts_at_local time not null,
  ends_at_local time not null,
  valid_from date not null default current_date,
  valid_until date,
  slot_interval_minutes integer not null default 50 check (slot_interval_minutes between 5 and 480),
  status text not null default 'active' check (status in ('active','inactive')),
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint professional_availability_time_ck check (ends_at_local > starts_at_local),
  constraint professional_availability_dates_ck check (valid_until is null or valid_until >= valid_from),
  constraint professional_availability_clinic_fk
    foreign key (clinic_id, organization_id)
    references psychology.clinics(id, organization_id) on delete restrict,
  constraint professional_availability_professional_fk
    foreign key (professional_id, organization_id)
    references psychology.professionals(id, organization_id) on delete restrict
);

create index if not exists professional_availability_lookup_idx
on psychology.professional_availability
(organization_id, clinic_id, professional_id, weekday, status, valid_from, valid_until);

create table if not exists psychology.professional_time_off (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id) on delete restrict,
  clinic_id uuid not null,
  professional_id uuid not null,
  starts_on date not null,
  ends_on date not null,
  all_day boolean not null default true,
  starts_at_local time,
  ends_at_local time,
  reason text,
  status text not null default 'active' check (status in ('active','cancelled')),
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint professional_time_off_dates_ck check (ends_on >= starts_on),
  constraint professional_time_off_time_ck check (
    (all_day and starts_at_local is null and ends_at_local is null)
    or
    (not all_day and starts_at_local is not null and ends_at_local is not null and ends_at_local > starts_at_local)
  ),
  constraint professional_time_off_clinic_fk
    foreign key (clinic_id, organization_id)
    references psychology.clinics(id, organization_id) on delete restrict,
  constraint professional_time_off_professional_fk
    foreign key (professional_id, organization_id)
    references psychology.professionals(id, organization_id) on delete restrict
);

create index if not exists professional_time_off_lookup_idx
on psychology.professional_time_off
(organization_id, clinic_id, professional_id, starts_on, ends_on)
where status = 'active';

alter table psychology.professional_availability enable row level security;
alter table psychology.professional_availability force row level security;
alter table psychology.professional_time_off enable row level security;
alter table psychology.professional_time_off force row level security;

drop policy if exists professional_availability_read on psychology.professional_availability;
create policy professional_availability_read on psychology.professional_availability
for select to authenticated
using (
  core.has_org_permission(organization_id, 'psychology.schedule.manage')
  or core.has_org_permission(organization_id, 'psychology.schedule.read')
);

drop policy if exists professional_availability_insert on psychology.professional_availability;
create policy professional_availability_insert on psychology.professional_availability
for insert to authenticated
with check (
  core.has_org_permission(organization_id, 'psychology.schedule.manage')
);

drop policy if exists professional_availability_update on psychology.professional_availability;
create policy professional_availability_update on psychology.professional_availability
for update to authenticated
using (core.has_org_permission(organization_id, 'psychology.schedule.manage'))
with check (core.has_org_permission(organization_id, 'psychology.schedule.manage'));

drop policy if exists professional_availability_delete on psychology.professional_availability;
create policy professional_availability_delete on psychology.professional_availability
for delete to authenticated
using (core.has_org_permission(organization_id, 'psychology.schedule.manage'));

drop policy if exists professional_time_off_read on psychology.professional_time_off;
create policy professional_time_off_read on psychology.professional_time_off
for select to authenticated
using (
  core.has_org_permission(organization_id, 'psychology.schedule.manage')
  or core.has_org_permission(organization_id, 'psychology.schedule.read')
);

drop policy if exists professional_time_off_insert on psychology.professional_time_off;
create policy professional_time_off_insert on psychology.professional_time_off
for insert to authenticated
with check (core.has_org_permission(organization_id, 'psychology.schedule.manage'));

drop policy if exists professional_time_off_update on psychology.professional_time_off;
create policy professional_time_off_update on psychology.professional_time_off
for update to authenticated
using (core.has_org_permission(organization_id, 'psychology.schedule.manage'))
with check (core.has_org_permission(organization_id, 'psychology.schedule.manage'));

drop policy if exists professional_time_off_delete on psychology.professional_time_off;
create policy professional_time_off_delete on psychology.professional_time_off
for delete to authenticated
using (core.has_org_permission(organization_id, 'psychology.schedule.manage'));

revoke all on psychology.professional_availability, psychology.professional_time_off from anon;
grant select, insert, update, delete on psychology.professional_availability, psychology.professional_time_off to authenticated;
