-- Keep the standard own-request permissions on newly created operational roles.
-- The role-specific management permissions remain unchanged.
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
  (r.role_key='maintenance_technician' AND p.permission_code IN ('maintenance.read','maintenance.work_order.execute','maintenance.request.create','maintenance.request.read_own','it.support.request.create','it.support.request.read_own'))
  OR
  (r.role_key='it_support_agent' AND p.permission_code IN ('it.support.read','it.support.ticket.manage','it.support.ticket.assign','it.support.ticket.resolve','it.support.ticket.close','it.support.request.create','it.support.request.read_own','maintenance.request.create','maintenance.request.read_own'))
 WHERE r.organization_id=NEW.organization_id AND r.role_key IN ('maintenance_technician','it_support_agent') AND r.status='active'
 ON CONFLICT DO NOTHING;
 RETURN NEW;
END;
$$;

INSERT INTO core.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM core.roles r JOIN core.permissions p ON
 (r.role_key='maintenance_technician' AND p.permission_code IN ('maintenance.request.create','maintenance.request.read_own','it.support.request.create','it.support.request.read_own'))
 OR
 (r.role_key='it_support_agent' AND p.permission_code IN ('it.support.request.create','it.support.request.read_own','maintenance.request.create','maintenance.request.read_own'))
WHERE r.role_key IN ('maintenance_technician','it_support_agent') AND r.status='active'
ON CONFLICT DO NOTHING;
