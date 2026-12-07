
create table core.organization_capacity_profiles (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null unique references core.organizations(id) on delete restrict,
 institution_type text not null check (institution_type in (
  'medical_office','clinic','polyclinic','hospital','maternity','diagnostic_center',
  'psychology_clinic','rehabilitation_center','day_surgery','hospital_network','other'
 )),
 employee_count integer not null check(employee_count between 1 and 1000000),
 size_band text generated always as (
  case
   when employee_count between 1 and 10 then 'micro_1_10'
   when employee_count between 11 and 50 then 'small_11_50'
   when employee_count between 51 and 150 then 'medium_51_150'
   when employee_count between 151 and 500 then 'large_151_500'
   when employee_count between 501 and 1000 then 'very_large_501_1000'
   else 'enterprise_1001_plus'
  end
 ) stored,
 facility_count integer not null default 1 check(facility_count between 1 and 10000),
 operating_model text not null default 'single_facility'
  check(operating_model in ('single_facility','multi_facility','network')),
 service_lines text[] not null default array['outpatient']::text[],
 inpatient_enabled boolean not null default false,
 planned_bed_capacity integer check(planned_bed_capacity between 1 and 100000),
 estimated_daily_patients integer check(estimated_daily_patients between 1 and 1000000),
 onboarding_completed boolean not null default false,
 configuration_notes text,
 created_by uuid references auth.users(id),
 updated_by uuid references auth.users(id),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 constraint organization_capacity_service_lines_valid check (
  service_lines <@ array['outpatient','inpatient','emergency','surgery','maternity','pediatrics','laboratory','imaging','pharmacy','psychology','rehabilitation','home_care']::text[]
  and cardinality(service_lines) > 0
 ),
 constraint organization_capacity_inpatient_consistency check (
  (inpatient_enabled and 'inpatient' = any(service_lines))
  or (not inpatient_enabled and not ('inpatient' = any(service_lines)))
 ),
 constraint organization_capacity_beds_consistency check (
  (inpatient_enabled and planned_bed_capacity is not null)
  or (not inpatient_enabled and planned_bed_capacity is null)
 ),
 constraint organization_capacity_model_consistency check (
  (facility_count = 1 and operating_model = 'single_facility')
  or (facility_count > 1 and operating_model in ('multi_facility','network'))
 )
);

alter table core.organization_capacity_profiles enable row level security;
alter table core.organization_capacity_profiles force row level security;
grant select,insert,update on core.organization_capacity_profiles to authenticated;

create policy organization_capacity_profile_read
on core.organization_capacity_profiles for select to authenticated
using(core.has_org_permission(organization_id,'organization.capacity.read'));

create policy organization_capacity_profile_insert
on core.organization_capacity_profiles for insert to authenticated
with check(core.has_org_permission(organization_id,'organization.capacity.manage'));

create policy organization_capacity_profile_update
on core.organization_capacity_profiles for update to authenticated
using(core.has_org_permission(organization_id,'organization.capacity.manage'))
with check(core.has_org_permission(organization_id,'organization.capacity.manage'));

insert into core.permissions(permission_code,description,domain)
values
 ('organization.capacity.read','Consultar classificação e capacidade operacional da instituição','organization'),
 ('organization.capacity.manage','Configurar dimensão, serviços e capacidade da instituição','organization')
on conflict(permission_code) do update set description=excluded.description,domain=excluded.domain;

insert into core.role_permissions(role_id,permission_id)
select r.id,p.id from core.roles r cross join core.permissions p
where r.organization_id='116dfb29-ec22-4aef-9eb3-cc5f5cd064eb'::uuid
and r.role_key in ('group_owner','hospital_admin')
and p.permission_code in ('organization.capacity.read','organization.capacity.manage')
on conflict do nothing;

create or replace function core.get_organization_capacity_blueprint(p_organization_id uuid)
returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
 v_profile core.organization_capacity_profiles%rowtype;
 v_departments jsonb;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if not core.has_org_permission(p_organization_id,'organization.capacity.read') then
  raise exception 'Insufficient permission to view organization capacity';
 end if;
 select * into v_profile from core.organization_capacity_profiles
 where organization_id=p_organization_id;
 if not found then raise exception 'Organization capacity profile not configured'; end if;

 select coalesce(jsonb_agg(jsonb_build_object(
  'department_code',d.department_code,'name',d.name,'department_type',d.department_type,'status',d.status
 ) order by d.name),'[]'::jsonb)
 into v_departments
 from core.departments d
 join core.facilities f on f.id=d.facility_id and f.organization_id=d.organization_id
 where d.organization_id=p_organization_id and d.status='active';

 return jsonb_build_object(
  'organization_id',p_organization_id,
  'institution_type',v_profile.institution_type,
  'employee_count',v_profile.employee_count,
  'size_band',v_profile.size_band,
  'facility_count',v_profile.facility_count,
  'operating_model',v_profile.operating_model,
  'service_lines',to_jsonb(v_profile.service_lines),
  'inpatient_enabled',v_profile.inpatient_enabled,
  'planned_bed_capacity',v_profile.planned_bed_capacity,
  'estimated_daily_patients',v_profile.estimated_daily_patients,
  'active_departments',v_departments,
  'provisioning_mode','manual_confirmation_required'
 );
end;
$$;
revoke all on function core.get_organization_capacity_blueprint(uuid) from public,anon;
grant execute on function core.get_organization_capacity_blueprint(uuid) to authenticated;
