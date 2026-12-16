-- OT-014 / OT-015 — operational profiles need facility-wide scope only for their own domains.
-- They receive no clinical, patient, finance or pharmacy permissions.
CREATE OR REPLACE FUNCTION core.has_facility_department_access(
  p_organization_id uuid,p_facility_id uuid,p_department_id uuid
)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog','core'
AS $$
 SELECT EXISTS(
  SELECT 1 FROM core.organization_memberships m
  JOIN core.roles r ON r.id=m.role_id AND r.organization_id=m.organization_id
  WHERE m.organization_id=p_organization_id AND m.user_id=auth.uid() AND m.membership_status='active'
   AND (
    r.role_key IN ('group_owner','institution_admin')
    OR (r.role_key IN ('maintenance_technician','it_support_agent') AND EXISTS(
      SELECT 1 FROM core.user_facilities uf WHERE uf.organization_id=p_organization_id AND uf.user_id=auth.uid() AND uf.facility_id=p_facility_id
    ))
    OR (
      EXISTS(SELECT 1 FROM core.user_facilities uf WHERE uf.organization_id=p_organization_id AND uf.user_id=auth.uid() AND uf.facility_id=p_facility_id)
      AND EXISTS(SELECT 1 FROM core.user_departments ud WHERE ud.organization_id=p_organization_id AND ud.user_id=auth.uid() AND ud.department_id=p_department_id)
    )
   )
 );
$$;

-- Add dedicated operational departments to the existing pilot facility only.
-- Existing clinical departments and other institutions are left unchanged.
INSERT INTO core.departments(organization_id,facility_id,name,department_code,department_type,status)
SELECT f.organization_id,f.id,v.name,v.code,v.department_type,'active'
FROM core.facilities f
CROSS JOIN (VALUES
 ('Manutenção e Infra-estruturas','MNT','maintenance'),
 ('Informática e Helpdesk','ITD','it_support')
) AS v(name,code,department_type)
WHERE f.facility_code='NOVA-TEST-001'
 AND NOT EXISTS(SELECT 1 FROM core.departments d WHERE d.organization_id=f.organization_id AND d.facility_id=f.id AND d.department_code=v.code);
