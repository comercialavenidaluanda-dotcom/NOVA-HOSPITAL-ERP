
-- Add missing FK indexes reported by Supabase Performance Advisor.
create index if not exists hospital_professionals_created_by_idx
  on hospital.professionals (created_by);
create index if not exists hospital_professionals_department_org_idx
  on hospital.professionals (department_id, organization_id);
create index if not exists hospital_professionals_facility_org_idx
  on hospital.professionals (facility_id, organization_id);
create index if not exists hospital_services_created_by_idx
  on hospital.services (created_by);
create index if not exists hospital_services_department_org_idx
  on hospital.services (department_id, organization_id);
create index if not exists hospital_services_facility_org_idx
  on hospital.services (facility_id, organization_id);

-- Replace overlapping ALL + SELECT policies with equivalent command-specific
-- policies, preserving permissions while avoiding duplicate permissive SELECT checks.
drop policy if exists professionals_manage on hospital.professionals;
drop policy if exists professionals_read on hospital.professionals;

create policy professionals_read on hospital.professionals
for select to authenticated
using (
  user_id = (select auth.uid())
  or (
    core.is_org_member(organization_id)
    and core.has_org_permission(organization_id, 'professionals.read')
    and core.has_facility_department_access(organization_id, facility_id, department_id)
  )
  or (
    core.has_org_permission(organization_id, 'professionals.manage')
    and core.has_facility_department_access(organization_id, facility_id, department_id)
  )
);

create policy professionals_insert on hospital.professionals
for insert to authenticated
with check (
  core.has_org_permission(organization_id, 'professionals.manage')
  and core.has_facility_department_access(organization_id, facility_id, department_id)
);

create policy professionals_update on hospital.professionals
for update to authenticated
using (
  core.has_org_permission(organization_id, 'professionals.manage')
  and core.has_facility_department_access(organization_id, facility_id, department_id)
)
with check (
  core.has_org_permission(organization_id, 'professionals.manage')
  and core.has_facility_department_access(organization_id, facility_id, department_id)
);

create policy professionals_delete on hospital.professionals
for delete to authenticated
using (
  core.has_org_permission(organization_id, 'professionals.manage')
  and core.has_facility_department_access(organization_id, facility_id, department_id)
);

drop policy if exists services_manage on hospital.services;
drop policy if exists services_read on hospital.services;

create policy services_read on hospital.services
for select to authenticated
using (
  (
    core.is_org_member(organization_id)
    and core.has_org_permission(organization_id, 'services.read')
    and core.has_facility_department_access(organization_id, facility_id, department_id)
  )
  or (
    core.has_org_permission(organization_id, 'services.manage')
    and core.has_facility_department_access(organization_id, facility_id, department_id)
  )
);

create policy services_insert on hospital.services
for insert to authenticated
with check (
  core.has_org_permission(organization_id, 'services.manage')
  and core.has_facility_department_access(organization_id, facility_id, department_id)
);

create policy services_update on hospital.services
for update to authenticated
using (
  core.has_org_permission(organization_id, 'services.manage')
  and core.has_facility_department_access(organization_id, facility_id, department_id)
)
with check (
  core.has_org_permission(organization_id, 'services.manage')
  and core.has_facility_department_access(organization_id, facility_id, department_id)
);

create policy services_delete on hospital.services
for delete to authenticated
using (
  core.has_org_permission(organization_id, 'services.manage')
  and core.has_facility_department_access(organization_id, facility_id, department_id)
);
