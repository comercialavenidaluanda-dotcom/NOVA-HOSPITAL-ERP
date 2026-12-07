
begin;

-- Cover foreign keys used by tenant and facility joins.
create index if not exists idx_departments_org on core.departments(organization_id);
create index if not exists idx_departments_facility_org on core.departments(facility_id, organization_id);
create index if not exists idx_facilities_created_by on core.facilities(created_by);
create index if not exists idx_facilities_group_org on core.facilities(hospital_group_id, organization_id);
create index if not exists idx_organizations_created_by on core.organizations(created_by);
create index if not exists idx_memberships_role_org on core.organization_memberships(role_id, organization_id);
create index if not exists idx_role_permissions_permission on core.role_permissions(permission_id);
create index if not exists idx_user_facilities_facility_org on core.user_facilities(facility_id, organization_id);
create index if not exists idx_user_departments_department_org on core.user_departments(department_id, organization_id);
create index if not exists idx_audit_facility_org on audit.audit_events(facility_id, organization_id);
create index if not exists idx_audit_actor on audit.audit_events(actor_user_id);

-- Keep profile self-service limited to non-privileged profile fields.
revoke update on core.user_profiles from authenticated;
grant update (full_name, preferred_name, phone_e164, locale) on core.user_profiles to authenticated;

-- Replace broad ALL policies with operation-specific policies to avoid
-- duplicate permissive SELECT policies and make write boundaries explicit.
drop policy if exists hospital_groups_manage on core.hospital_groups;
create policy hospital_groups_insert on core.hospital_groups for insert to authenticated
  with check (core.has_org_permission(organization_id,'groups.manage'));
create policy hospital_groups_update on core.hospital_groups for update to authenticated
  using (core.has_org_permission(organization_id,'groups.manage'))
  with check (core.has_org_permission(organization_id,'groups.manage'));
create policy hospital_groups_delete on core.hospital_groups for delete to authenticated
  using (core.has_org_permission(organization_id,'groups.manage'));

drop policy if exists facilities_manage on core.facilities;
create policy facilities_insert on core.facilities for insert to authenticated
  with check (core.has_org_permission(organization_id,'facilities.manage'));
create policy facilities_update on core.facilities for update to authenticated
  using (core.has_org_permission(organization_id,'facilities.manage'))
  with check (core.has_org_permission(organization_id,'facilities.manage'));
create policy facilities_delete on core.facilities for delete to authenticated
  using (core.has_org_permission(organization_id,'facilities.manage'));

drop policy if exists departments_manage on core.departments;
create policy departments_insert on core.departments for insert to authenticated
  with check (core.has_org_permission(organization_id,'departments.manage'));
create policy departments_update on core.departments for update to authenticated
  using (core.has_org_permission(organization_id,'departments.manage'))
  with check (core.has_org_permission(organization_id,'departments.manage'));
create policy departments_delete on core.departments for delete to authenticated
  using (core.has_org_permission(organization_id,'departments.manage'));

drop policy if exists roles_manage on core.roles;
create policy roles_insert on core.roles for insert to authenticated
  with check (core.has_org_permission(organization_id,'roles.manage'));
create policy roles_update on core.roles for update to authenticated
  using (core.has_org_permission(organization_id,'roles.manage'))
  with check (core.has_org_permission(organization_id,'roles.manage'));
create policy roles_delete on core.roles for delete to authenticated
  using (core.has_org_permission(organization_id,'roles.manage'));

drop policy if exists role_permissions_manage on core.role_permissions;
create policy role_permissions_insert on core.role_permissions for insert to authenticated
  with check (exists (
    select 1 from core.roles r
    where r.id = role_permissions.role_id
      and core.has_org_permission(r.organization_id,'roles.manage')
  ));
create policy role_permissions_update on core.role_permissions for update to authenticated
  using (exists (
    select 1 from core.roles r
    where r.id = role_permissions.role_id
      and core.has_org_permission(r.organization_id,'roles.manage')
  ))
  with check (exists (
    select 1 from core.roles r
    where r.id = role_permissions.role_id
      and core.has_org_permission(r.organization_id,'roles.manage')
  ));
create policy role_permissions_delete on core.role_permissions for delete to authenticated
  using (exists (
    select 1 from core.roles r
    where r.id = role_permissions.role_id
      and core.has_org_permission(r.organization_id,'roles.manage')
  ));

drop policy if exists memberships_manage on core.organization_memberships;
create policy memberships_insert on core.organization_memberships for insert to authenticated
  with check (core.has_org_permission(organization_id,'users.manage'));
create policy memberships_update on core.organization_memberships for update to authenticated
  using (core.has_org_permission(organization_id,'users.manage'))
  with check (core.has_org_permission(organization_id,'users.manage'));
create policy memberships_delete on core.organization_memberships for delete to authenticated
  using (core.has_org_permission(organization_id,'users.manage'));

drop policy if exists user_facilities_manage on core.user_facilities;
create policy user_facilities_insert on core.user_facilities for insert to authenticated
  with check (core.has_org_permission(organization_id,'users.manage'));
create policy user_facilities_update on core.user_facilities for update to authenticated
  using (core.has_org_permission(organization_id,'users.manage'))
  with check (core.has_org_permission(organization_id,'users.manage'));
create policy user_facilities_delete on core.user_facilities for delete to authenticated
  using (core.has_org_permission(organization_id,'users.manage'));

drop policy if exists user_departments_manage on core.user_departments;
create policy user_departments_insert on core.user_departments for insert to authenticated
  with check (core.has_org_permission(organization_id,'users.manage'));
create policy user_departments_update on core.user_departments for update to authenticated
  using (core.has_org_permission(organization_id,'users.manage'))
  with check (core.has_org_permission(organization_id,'users.manage'));
create policy user_departments_delete on core.user_departments for delete to authenticated
  using (core.has_org_permission(organization_id,'users.manage'));

-- Cache the JWT subject once per statement in the remaining direct-auth policies.
drop policy if exists profiles_read_self_or_admin on core.user_profiles;
create policy profiles_read_self_or_admin on core.user_profiles for select to authenticated using (
  user_id = (select auth.uid()) or exists (
    select 1 from core.organization_memberships m
    where m.user_id = core.user_profiles.user_id
      and core.has_org_permission(m.organization_id,'users.read')
  )
);
drop policy if exists profiles_update_self on core.user_profiles;
create policy profiles_update_self on core.user_profiles for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

drop policy if exists permissions_read_authenticated on core.permissions;
create policy permissions_read_authenticated on core.permissions for select to authenticated using (exists (
  select 1 from core.organization_memberships m
  where m.user_id = (select auth.uid()) and m.membership_status = 'active'
));

drop policy if exists memberships_read_self_or_admin on core.organization_memberships;
create policy memberships_read_self_or_admin on core.organization_memberships for select to authenticated using (
  user_id = (select auth.uid()) or core.has_org_permission(organization_id,'users.read')
);

drop policy if exists user_facilities_read_self_or_admin on core.user_facilities;
create policy user_facilities_read_self_or_admin on core.user_facilities for select to authenticated using (
  user_id = (select auth.uid()) or core.has_org_permission(organization_id,'users.read')
);

drop policy if exists user_departments_read_self_or_admin on core.user_departments;
create policy user_departments_read_self_or_admin on core.user_departments for select to authenticated using (
  user_id = (select auth.uid()) or core.has_org_permission(organization_id,'users.read')
);

commit;
