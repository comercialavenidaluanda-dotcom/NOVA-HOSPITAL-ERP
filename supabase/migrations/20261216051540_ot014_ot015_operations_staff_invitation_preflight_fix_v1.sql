-- Correct the invitation preflight: the actor must have an active membership;
-- target-user duplicate membership is checked by api.provision_operations_staff after account lookup.
CREATE OR REPLACE FUNCTION api.can_invite_operations_staff(
 p_organization_id uuid,p_facility_id uuid,p_department_id uuid,p_actor_user_id uuid,p_staff_type text
)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog','core'
AS $$
 SELECT p_staff_type IN ('maintenance_technician','it_support_agent')
 AND EXISTS(
  SELECT 1 FROM core.organization_memberships m
  JOIN core.roles ar ON ar.id=m.role_id AND ar.organization_id=m.organization_id
  JOIN core.role_permissions rp ON rp.role_id=m.role_id
  JOIN core.permissions perm ON perm.id=rp.permission_id
  WHERE m.organization_id=p_organization_id AND m.user_id=p_actor_user_id
   AND m.membership_status='active' AND perm.permission_code='users.manage'
   AND (ar.role_key IN ('group_owner','organization_owner') OR (
    EXISTS(SELECT 1 FROM core.user_facilities uf WHERE uf.organization_id=p_organization_id AND uf.user_id=p_actor_user_id AND uf.facility_id=p_facility_id)
    AND EXISTS(SELECT 1 FROM core.user_departments ud WHERE ud.organization_id=p_organization_id AND ud.user_id=p_actor_user_id AND ud.department_id=p_department_id)
   ))
 )
 AND EXISTS(SELECT 1 FROM core.facilities f JOIN core.departments d ON d.facility_id=f.id AND d.organization_id=f.organization_id
  WHERE f.id=p_facility_id AND f.organization_id=p_organization_id AND f.status='active' AND d.id=p_department_id AND d.status='active')
 AND EXISTS(SELECT 1 FROM core.roles r WHERE r.organization_id=p_organization_id AND r.role_key=p_staff_type AND r.status='active');
$$;
