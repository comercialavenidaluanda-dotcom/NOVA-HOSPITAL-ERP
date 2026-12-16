-- OT-014 / OT-015 — operational staff roles and secure onboarding.
-- Reuses organization memberships, profiles, facilities and departments.
-- Non-clinical operations staff are not inserted into hospital.professionals.

CREATE OR REPLACE FUNCTION api.seed_operations_staff_roles()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'pg_catalog','core'
AS $$
BEGIN
  IF NEW.role_key NOT IN ('group_owner','organization_owner') OR NEW.organization_id IS NULL THEN RETURN NEW; END IF;
  INSERT INTO core.roles(organization_id,role_key,display_name,description,is_system,status)
  VALUES
   (NEW.organization_id,'maintenance_technician','Técnico de Manutenção','Executa ordens de serviço atribuídas, dentro das unidades e departamentos autorizados.',true,'active'),
   (NEW.organization_id,'it_support_agent','Agente de Helpdesk','Gere tickets de assistência informática, sem acesso automático a incidentes de segurança nem à configuração de SLA.',true,'active')
  ON CONFLICT(organization_id,role_key) DO NOTHING;
  INSERT INTO core.role_permissions(role_id,permission_id)
  SELECT r.id,p.id FROM core.roles r JOIN core.permissions p ON
   (r.role_key='maintenance_technician' AND p.permission_code IN ('maintenance.read','maintenance.work_order.execute','maintenance.request.read_own')) OR
   (r.role_key='it_support_agent' AND p.permission_code IN ('it.support.read','it.support.ticket.manage','it.support.ticket.assign','it.support.ticket.resolve','it.support.ticket.close'))
  WHERE r.organization_id=NEW.organization_id AND r.role_key IN ('maintenance_technician','it_support_agent') AND r.status='active'
  ON CONFLICT DO NOTHING;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_seed_operations_staff_roles ON core.roles;
CREATE TRIGGER trg_seed_operations_staff_roles AFTER INSERT ON core.roles
FOR EACH ROW EXECUTE FUNCTION api.seed_operations_staff_roles();

INSERT INTO core.roles(organization_id,role_key,display_name,description,is_system,status)
SELECT o.id,v.role_key,v.display_name,v.description,true,'active'
FROM core.organizations o
CROSS JOIN (VALUES
 ('maintenance_technician','Técnico de Manutenção','Executa ordens de serviço atribuídas, dentro das unidades e departamentos autorizados.'),
 ('it_support_agent','Agente de Helpdesk','Gere tickets de assistência informática, sem acesso automático a incidentes de segurança nem à configuração de SLA.')
) v(role_key,display_name,description)
WHERE o.status='active'
ON CONFLICT(organization_id,role_key) DO NOTHING;

INSERT INTO core.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM core.roles r JOIN core.permissions p ON
 (r.role_key='maintenance_technician' AND p.permission_code IN ('maintenance.read','maintenance.work_order.execute','maintenance.request.read_own')) OR
 (r.role_key='it_support_agent' AND p.permission_code IN ('it.support.read','it.support.ticket.manage','it.support.ticket.assign','it.support.ticket.resolve','it.support.ticket.close'))
WHERE r.role_key IN ('maintenance_technician','it_support_agent') AND r.status='active'
ON CONFLICT DO NOTHING;

CREATE OR REPLACE FUNCTION api.can_invite_operations_staff(p_organization_id uuid,p_facility_id uuid,p_department_id uuid,p_actor_user_id uuid,p_staff_type text)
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
 AND EXISTS(SELECT 1 FROM core.roles r WHERE r.organization_id=p_organization_id AND r.role_key=p_staff_type AND r.status='active')
 AND NOT EXISTS(SELECT 1 FROM core.organization_memberships m WHERE m.organization_id=p_organization_id AND m.user_id=p_actor_user_id AND m.membership_status='active');
$$;

CREATE OR REPLACE FUNCTION api.provision_operations_staff(p_organization_id uuid,p_facility_id uuid,p_department_id uuid,p_user_id uuid,p_actor_user_id uuid,p_full_name text,p_staff_type text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog','core','audit','auth'
AS $$
DECLARE v_role_id uuid; v_membership_id uuid; v_group_owner boolean; v_can_manage boolean;
BEGIN
 IF p_user_id IS NULL OR p_actor_user_id IS NULL THEN RAISE EXCEPTION 'ACTOR_AND_USER_REQUIRED'; END IF;
 IF length(btrim(coalesce(p_full_name,''))) NOT BETWEEN 2 AND 160 THEN RAISE EXCEPTION 'INVALID_FULL_NAME'; END IF;
 IF p_staff_type NOT IN ('maintenance_technician','it_support_agent') THEN RAISE EXCEPTION 'INVALID_OPERATIONS_STAFF_TYPE'; END IF;
 IF NOT EXISTS(SELECT 1 FROM auth.users u WHERE u.id=p_user_id AND u.deleted_at IS NULL) THEN RAISE EXCEPTION 'AUTH_USER_NOT_FOUND'; END IF;
 SELECT EXISTS(SELECT 1 FROM core.organization_memberships m JOIN core.roles r ON r.id=m.role_id AND r.organization_id=m.organization_id
  WHERE m.organization_id=p_organization_id AND m.user_id=p_actor_user_id AND m.membership_status='active' AND r.role_key IN ('group_owner','organization_owner')) INTO v_group_owner;
 SELECT EXISTS(SELECT 1 FROM core.organization_memberships m JOIN core.role_permissions rp ON rp.role_id=m.role_id
  JOIN core.permissions perm ON perm.id=rp.permission_id WHERE m.organization_id=p_organization_id AND m.user_id=p_actor_user_id
  AND m.membership_status='active' AND perm.permission_code='users.manage') INTO v_can_manage;
 IF NOT v_can_manage THEN RAISE EXCEPTION 'USERS_MANAGE_REQUIRED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM core.facilities f JOIN core.departments d ON d.facility_id=f.id AND d.organization_id=f.organization_id
  WHERE f.id=p_facility_id AND f.organization_id=p_organization_id AND f.status='active' AND d.id=p_department_id AND d.status='active')
 THEN RAISE EXCEPTION 'FACILITY_OR_DEPARTMENT_INVALID'; END IF;
 IF NOT v_group_owner AND NOT (
  EXISTS(SELECT 1 FROM core.user_facilities uf WHERE uf.organization_id=p_organization_id AND uf.user_id=p_actor_user_id AND uf.facility_id=p_facility_id)
  AND EXISTS(SELECT 1 FROM core.user_departments ud WHERE ud.organization_id=p_organization_id AND ud.user_id=p_actor_user_id AND ud.department_id=p_department_id)
 ) THEN RAISE EXCEPTION 'DEPARTMENT_SCOPE_REQUIRED'; END IF;
 SELECT id INTO v_role_id FROM core.roles WHERE organization_id=p_organization_id AND role_key=p_staff_type AND status='active';
 IF v_role_id IS NULL THEN RAISE EXCEPTION 'OPERATIONS_ROLE_NOT_CONFIGURED'; END IF;
 IF EXISTS(SELECT 1 FROM core.organization_memberships WHERE organization_id=p_organization_id AND user_id=p_user_id) THEN RAISE EXCEPTION 'USER_ALREADY_MEMBER_OF_ORGANIZATION'; END IF;
 INSERT INTO core.user_profiles(user_id,full_name,status) VALUES(p_user_id,btrim(p_full_name),'active')
 ON CONFLICT(user_id) DO UPDATE SET full_name=EXCLUDED.full_name,updated_at=now();
 INSERT INTO core.organization_memberships(organization_id,user_id,role_id,membership_status,activated_at)
 VALUES(p_organization_id,p_user_id,v_role_id,'active',now()) RETURNING id INTO v_membership_id;
 INSERT INTO core.user_facilities(organization_id,user_id,facility_id,access_level) VALUES(p_organization_id,p_user_id,p_facility_id,'assigned');
 INSERT INTO core.user_departments(organization_id,user_id,department_id) VALUES(p_organization_id,p_user_id,p_department_id);
 INSERT INTO audit.audit_events(organization_id,facility_id,actor_user_id,event_type,action,resource_type,resource_id,purpose,metadata)
 VALUES(p_organization_id,p_facility_id,p_actor_user_id,'operations_staff.invited','create','organization_membership',v_membership_id,
 'Operations staff onboarding',jsonb_build_object('user_id',p_user_id,'department_id',p_department_id,'role_key',p_staff_type));
 RETURN v_membership_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.hospital_can_invite_operations_staff(p_organization_id uuid,p_facility_id uuid,p_department_id uuid,p_actor_user_id uuid,p_staff_type text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog','api'
AS $$ SELECT api.can_invite_operations_staff(p_organization_id,p_facility_id,p_department_id,p_actor_user_id,p_staff_type); $$;

CREATE OR REPLACE FUNCTION public.hospital_provision_operations_staff(p_organization_id uuid,p_facility_id uuid,p_department_id uuid,p_user_id uuid,p_actor_user_id uuid,p_full_name text,p_staff_type text)
RETURNS uuid LANGUAGE sql SECURITY DEFINER SET search_path TO 'pg_catalog','api'
AS $$ SELECT api.provision_operations_staff(p_organization_id,p_facility_id,p_department_id,p_user_id,p_actor_user_id,p_full_name,p_staff_type); $$;

REVOKE ALL ON FUNCTION api.can_invite_operations_staff(uuid,uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION api.provision_operations_staff(uuid,uuid,uuid,uuid,uuid,text,text) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.hospital_can_invite_operations_staff(uuid,uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.hospital_provision_operations_staff(uuid,uuid,uuid,uuid,uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION api.can_invite_operations_staff(uuid,uuid,uuid,uuid,text) TO service_role;
GRANT EXECUTE ON FUNCTION api.provision_operations_staff(uuid,uuid,uuid,uuid,uuid,text,text) TO service_role;
GRANT EXECUTE ON FUNCTION public.hospital_can_invite_operations_staff(uuid,uuid,uuid,uuid,text) TO service_role;
GRANT EXECUTE ON FUNCTION public.hospital_provision_operations_staff(uuid,uuid,uuid,uuid,uuid,text,text) TO service_role;
