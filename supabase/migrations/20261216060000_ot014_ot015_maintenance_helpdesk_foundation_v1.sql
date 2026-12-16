-- OT-014 / OT-015 — additive maintenance and IT helpdesk foundation.
-- Reuses core tenancy, roles, permissions, audit and existing diagnostic equipment.
-- Does not create a parallel asset inventory or modify existing clinical records.

INSERT INTO core.permissions (permission_code, description, domain)
VALUES
 ('maintenance.read','Consultar pedidos e ordens de manutenção autorizados.','maintenance'),
 ('maintenance.request.create','Comunicar avarias e solicitar intervenções.','maintenance'),
 ('maintenance.request.read_own','Consultar pedidos de manutenção submetidos pelo próprio.','maintenance'),
 ('maintenance.request.manage','Triar e gerir pedidos de manutenção.','maintenance'),
 ('maintenance.work_order.assign','Atribuir e gerir ordens de serviço.','maintenance'),
 ('maintenance.work_order.execute','Registar intervenções e execução técnica.','maintenance'),
 ('maintenance.work_order.validate','Validar a reposição do serviço e concluir ordens.','maintenance'),
 ('maintenance.plan.manage','Configurar planos preventivos.','maintenance'),
 ('maintenance.asset.manage','Gerir referências de activos técnicos não clínicos.','maintenance'),
 ('maintenance.report.read','Consultar indicadores e relatórios de manutenção.','maintenance'),
 ('it.support.read','Consultar a fila de suporte autorizada.','it_support'),
 ('it.support.request.create','Abrir pedidos de assistência informática.','it_support'),
 ('it.support.request.read_own','Consultar os próprios pedidos de assistência.','it_support'),
 ('it.support.ticket.manage','Gerir tickets de Helpdesk.','it_support'),
 ('it.support.ticket.assign','Atribuir tickets a agentes e técnicos.','it_support'),
 ('it.support.ticket.resolve','Registar resolução técnica de tickets.','it_support'),
 ('it.support.ticket.close','Fechar ou reabrir tickets de suporte.','it_support'),
 ('it.support.sla.manage','Configurar níveis de serviço de Helpdesk.','it_support'),
 ('it.support.knowledge.manage','Gerir artigos da base de conhecimento.','it_support'),
 ('it.support.security_incident.read','Consultar incidentes de segurança informática.','it_support')
ON CONFLICT (permission_code) DO NOTHING;

-- Any active institutional role may report a maintenance fault or request IT assistance.
INSERT INTO core.role_permissions (role_id, permission_id)
SELECT r.id, p.id
FROM core.roles r
JOIN core.permissions p ON p.permission_code IN (
 'maintenance.request.create','maintenance.request.read_own',
 'it.support.request.create','it.support.request.read_own'
)
WHERE r.status='active'
ON CONFLICT DO NOTHING;

-- Institutional administrators receive management permissions. Technical permissions
-- remain assignable by the institution through its existing role-management workflow.
INSERT INTO core.role_permissions (role_id, permission_id)
SELECT r.id, p.id
FROM core.roles r
JOIN core.permissions p ON p.permission_code IN (
 'maintenance.read','maintenance.request.manage','maintenance.work_order.assign',
 'maintenance.work_order.execute','maintenance.work_order.validate',
 'maintenance.plan.manage','maintenance.asset.manage','maintenance.report.read',
 'it.support.read','it.support.ticket.manage','it.support.ticket.assign',
 'it.support.ticket.resolve','it.support.ticket.close','it.support.sla.manage',
 'it.support.knowledge.manage','it.support.security_incident.read'
)
WHERE r.status='active'
  AND r.role_key IN ('group_owner','institution_admin','hospital_admin')
ON CONFLICT DO NOTHING;

CREATE TABLE hospital.maintenance_requests (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
 facility_id uuid NOT NULL,
 department_id uuid NOT NULL,
 request_code text NOT NULL DEFAULT ('MNT-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,12))),
 requester_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT DEFAULT auth.uid(),
 request_type text NOT NULL CHECK (request_type IN ('breakdown','preventive','inspection','safety','other')),
 title text NOT NULL CHECK (length(btrim(title)) BETWEEN 3 AND 180),
 description text NOT NULL CHECK (length(btrim(description)) BETWEEN 3 AND 5000),
 priority text NOT NULL DEFAULT 'normal' CHECK (priority IN ('low','normal','high','critical')),
 status text NOT NULL DEFAULT 'submitted' CHECK (status IN ('submitted','triage','approved','rejected','converted','cancelled')),
 diagnostic_equipment_id uuid,
 location_label text,
 requested_at timestamptz NOT NULL DEFAULT now(),
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE (organization_id, request_code),
 UNIQUE (id, organization_id, facility_id),
 FOREIGN KEY (facility_id, organization_id) REFERENCES core.facilities(id, organization_id) ON DELETE RESTRICT,
 FOREIGN KEY (department_id, facility_id, organization_id) REFERENCES core.departments(id, facility_id, organization_id) ON DELETE RESTRICT,
 FOREIGN KEY (diagnostic_equipment_id, organization_id, facility_id)
   REFERENCES clinical.diagnostic_equipment(id, organization_id, facility_id) ON DELETE RESTRICT
);

CREATE TABLE hospital.maintenance_work_orders (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
 facility_id uuid NOT NULL,
 department_id uuid NOT NULL,
 request_id uuid NOT NULL,
 order_code text NOT NULL DEFAULT ('OS-MNT-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,10))),
 assigned_to uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
 priority text NOT NULL DEFAULT 'normal' CHECK (priority IN ('low','normal','high','critical')),
 status text NOT NULL DEFAULT 'approved' CHECK (status IN ('approved','assigned','in_progress','waiting_parts','completed','validated','cancelled')),
 diagnosis text,
 resolution_summary text,
 due_at timestamptz,
 started_at timestamptz,
 completed_at timestamptz,
 validated_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
 validated_at timestamptz,
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE (organization_id, order_code),
 UNIQUE (request_id),
 UNIQUE (id, organization_id, facility_id),
 FOREIGN KEY (facility_id, organization_id) REFERENCES core.facilities(id, organization_id) ON DELETE RESTRICT,
 FOREIGN KEY (department_id, facility_id, organization_id) REFERENCES core.departments(id, facility_id, organization_id) ON DELETE RESTRICT,
 FOREIGN KEY (request_id, organization_id, facility_id)
   REFERENCES hospital.maintenance_requests(id, organization_id, facility_id) ON DELETE RESTRICT,
 CHECK (validated_at IS NULL OR completed_at IS NOT NULL)
);

CREATE TABLE hospital.maintenance_interventions (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
 facility_id uuid NOT NULL,
 work_order_id uuid NOT NULL,
 performed_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 work_summary text NOT NULL CHECK (length(btrim(work_summary)) BETWEEN 3 AND 5000),
 started_at timestamptz,
 ended_at timestamptz,
 minutes_spent integer CHECK (minutes_spent IS NULL OR minutes_spent >= 0),
 materials_notes text,
 outcome text CHECK (outcome IS NULL OR outcome IN ('in_progress','resolved','needs_parts','escalated')),
 created_at timestamptz NOT NULL DEFAULT now(),
 FOREIGN KEY (work_order_id, organization_id, facility_id)
   REFERENCES hospital.maintenance_work_orders(id, organization_id, facility_id) ON DELETE RESTRICT,
 CHECK (started_at IS NULL OR ended_at IS NULL OR ended_at >= started_at)
);

CREATE TABLE hospital.maintenance_events (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
 facility_id uuid NOT NULL,
 request_id uuid,
 work_order_id uuid,
 event_type text NOT NULL,
 from_status text,
 to_status text,
 note text,
 actor_user_id uuid REFERENCES auth.users(id) ON DELETE RESTRICT DEFAULT auth.uid(),
 metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
 occurred_at timestamptz NOT NULL DEFAULT now(),
 FOREIGN KEY (request_id, organization_id, facility_id)
   REFERENCES hospital.maintenance_requests(id, organization_id, facility_id) ON DELETE RESTRICT,
 FOREIGN KEY (work_order_id, organization_id, facility_id)
   REFERENCES hospital.maintenance_work_orders(id, organization_id, facility_id) ON DELETE RESTRICT,
 CHECK (request_id IS NOT NULL OR work_order_id IS NOT NULL)
);

CREATE TABLE hospital.it_support_tickets (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
 facility_id uuid NOT NULL,
 department_id uuid NOT NULL,
 ticket_code text NOT NULL DEFAULT ('IT-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,12))),
 requester_user_id uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 category text NOT NULL CHECK (category IN ('hardware','software','erp','network','printing','account_access','security_incident','other')),
 subject text NOT NULL CHECK (length(btrim(subject)) BETWEEN 3 AND 180),
 description text NOT NULL CHECK (length(btrim(description)) BETWEEN 3 AND 5000),
 impact text NOT NULL DEFAULT 'medium' CHECK (impact IN ('low','medium','high')),
 urgency text NOT NULL DEFAULT 'medium' CHECK (urgency IN ('low','medium','high')),
 priority text NOT NULL DEFAULT 'normal' CHECK (priority IN ('low','normal','high','critical')),
 status text NOT NULL DEFAULT 'new' CHECK (status IN ('new','triage','assigned','in_progress','waiting_user','waiting_vendor','resolved','closed','reopened')),
 assigned_to uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
 assigned_at timestamptz,
 first_response_at timestamptz,
 response_due_at timestamptz,
 resolution_due_at timestamptz,
 resolved_at timestamptz,
 closed_at timestamptz,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE (organization_id, ticket_code),
 UNIQUE (id, organization_id, facility_id),
 FOREIGN KEY (facility_id, organization_id) REFERENCES core.facilities(id, organization_id) ON DELETE RESTRICT,
 FOREIGN KEY (department_id, facility_id, organization_id) REFERENCES core.departments(id, facility_id, organization_id) ON DELETE RESTRICT
);

CREATE TABLE hospital.it_support_messages (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
 facility_id uuid NOT NULL,
 ticket_id uuid NOT NULL,
 author_user_id uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 visibility text NOT NULL DEFAULT 'requester' CHECK (visibility IN ('requester','internal')),
 message text NOT NULL CHECK (length(btrim(message)) BETWEEN 1 AND 8000),
 created_at timestamptz NOT NULL DEFAULT now(),
 FOREIGN KEY (ticket_id, organization_id, facility_id)
   REFERENCES hospital.it_support_tickets(id, organization_id, facility_id) ON DELETE RESTRICT
);

CREATE TABLE hospital.it_support_events (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
 facility_id uuid NOT NULL,
 ticket_id uuid NOT NULL,
 event_type text NOT NULL,
 from_status text,
 to_status text,
 note text,
 actor_user_id uuid REFERENCES auth.users(id) ON DELETE RESTRICT DEFAULT auth.uid(),
 metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
 occurred_at timestamptz NOT NULL DEFAULT now(),
 FOREIGN KEY (ticket_id, organization_id, facility_id)
   REFERENCES hospital.it_support_tickets(id, organization_id, facility_id) ON DELETE RESTRICT
);

CREATE TABLE hospital.it_support_sla_policies (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
 priority text NOT NULL CHECK (priority IN ('low','normal','high','critical')),
 response_minutes integer NOT NULL CHECK (response_minutes > 0),
 resolution_minutes integer NOT NULL CHECK (resolution_minutes > 0),
 active boolean NOT NULL DEFAULT true,
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE (organization_id, priority)
);

CREATE INDEX maintenance_requests_scope_status_idx
 ON hospital.maintenance_requests (organization_id, facility_id, department_id, status, requested_at DESC);
CREATE INDEX maintenance_requests_requester_idx
 ON hospital.maintenance_requests (organization_id, requester_user_id, requested_at DESC);
CREATE INDEX maintenance_work_orders_scope_status_idx
 ON hospital.maintenance_work_orders (organization_id, facility_id, department_id, status, due_at);
CREATE INDEX maintenance_work_orders_assignee_idx
 ON hospital.maintenance_work_orders (organization_id, assigned_to, status);
CREATE INDEX maintenance_interventions_order_idx
 ON hospital.maintenance_interventions (organization_id, work_order_id, created_at DESC);
CREATE INDEX maintenance_events_request_idx
 ON hospital.maintenance_events (organization_id, request_id, occurred_at DESC);
CREATE INDEX maintenance_events_order_idx
 ON hospital.maintenance_events (organization_id, work_order_id, occurred_at DESC);
CREATE INDEX it_support_tickets_scope_status_idx
 ON hospital.it_support_tickets (organization_id, facility_id, department_id, status, priority, created_at DESC);
CREATE INDEX it_support_tickets_requester_idx
 ON hospital.it_support_tickets (organization_id, requester_user_id, created_at DESC);
CREATE INDEX it_support_tickets_assignee_idx
 ON hospital.it_support_tickets (organization_id, assigned_to, status);
CREATE INDEX it_support_messages_ticket_idx
 ON hospital.it_support_messages (organization_id, ticket_id, created_at);
CREATE INDEX it_support_events_ticket_idx
 ON hospital.it_support_events (organization_id, ticket_id, occurred_at DESC);

ALTER TABLE hospital.maintenance_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE hospital.maintenance_requests FORCE ROW LEVEL SECURITY;
ALTER TABLE hospital.maintenance_work_orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE hospital.maintenance_work_orders FORCE ROW LEVEL SECURITY;
ALTER TABLE hospital.maintenance_interventions ENABLE ROW LEVEL SECURITY;
ALTER TABLE hospital.maintenance_interventions FORCE ROW LEVEL SECURITY;
ALTER TABLE hospital.maintenance_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE hospital.maintenance_events FORCE ROW LEVEL SECURITY;
ALTER TABLE hospital.it_support_tickets ENABLE ROW LEVEL SECURITY;
ALTER TABLE hospital.it_support_tickets FORCE ROW LEVEL SECURITY;
ALTER TABLE hospital.it_support_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE hospital.it_support_messages FORCE ROW LEVEL SECURITY;
ALTER TABLE hospital.it_support_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE hospital.it_support_events FORCE ROW LEVEL SECURITY;
ALTER TABLE hospital.it_support_sla_policies ENABLE ROW LEVEL SECURITY;
ALTER TABLE hospital.it_support_sla_policies FORCE ROW LEVEL SECURITY;

CREATE POLICY maintenance_requests_read ON hospital.maintenance_requests
 FOR SELECT TO authenticated
 USING (
   (core.has_org_permission(organization_id,'maintenance.read')
    AND core.has_facility_department_access(organization_id,facility_id,department_id))
   OR
   (requester_user_id=auth.uid()
    AND core.has_org_permission(organization_id,'maintenance.request.read_own')
    AND core.has_facility_department_access(organization_id,facility_id,department_id))
 );
CREATE POLICY maintenance_requests_create ON hospital.maintenance_requests
 FOR INSERT TO authenticated
 WITH CHECK (
   requester_user_id=auth.uid()
   AND core.has_org_permission(organization_id,'maintenance.request.create')
   AND core.has_facility_department_access(organization_id,facility_id,department_id)
 );
CREATE POLICY maintenance_requests_manage ON hospital.maintenance_requests
 FOR UPDATE TO authenticated
 USING (core.has_org_permission(organization_id,'maintenance.request.manage')
   AND core.has_facility_department_access(organization_id,facility_id,department_id))
 WITH CHECK (core.has_org_permission(organization_id,'maintenance.request.manage')
   AND core.has_facility_department_access(organization_id,facility_id,department_id));

CREATE POLICY maintenance_work_orders_read ON hospital.maintenance_work_orders
 FOR SELECT TO authenticated
 USING (
   ((core.has_org_permission(organization_id,'maintenance.read')
     OR (assigned_to=auth.uid() AND core.has_org_permission(organization_id,'maintenance.work_order.execute')))
    AND core.has_facility_department_access(organization_id,facility_id,department_id))
   OR EXISTS (
     SELECT 1 FROM hospital.maintenance_requests q
     WHERE q.id=request_id AND q.organization_id=hospital.maintenance_work_orders.organization_id
       AND q.requester_user_id=auth.uid()
       AND core.has_org_permission(q.organization_id,'maintenance.request.read_own')
   )
 );
CREATE POLICY maintenance_work_orders_create ON hospital.maintenance_work_orders
 FOR INSERT TO authenticated
 WITH CHECK (core.has_org_permission(organization_id,'maintenance.work_order.assign')
   AND core.has_facility_department_access(organization_id,facility_id,department_id)
   AND created_by=auth.uid());
CREATE POLICY maintenance_work_orders_manage ON hospital.maintenance_work_orders
 FOR UPDATE TO authenticated
 USING (
   (core.has_org_permission(organization_id,'maintenance.work_order.assign')
    OR (assigned_to=auth.uid() AND core.has_org_permission(organization_id,'maintenance.work_order.execute'))
    OR core.has_org_permission(organization_id,'maintenance.work_order.validate'))
   AND core.has_facility_department_access(organization_id,facility_id,department_id)
 )
 WITH CHECK (
   (core.has_org_permission(organization_id,'maintenance.work_order.assign')
    OR (assigned_to=auth.uid() AND core.has_org_permission(organization_id,'maintenance.work_order.execute'))
    OR core.has_org_permission(organization_id,'maintenance.work_order.validate'))
   AND core.has_facility_department_access(organization_id,facility_id,department_id)
 );

CREATE POLICY maintenance_interventions_read ON hospital.maintenance_interventions
 FOR SELECT TO authenticated
 USING (core.has_org_permission(organization_id,'maintenance.read')
   AND EXISTS (SELECT 1 FROM hospital.maintenance_work_orders w
      WHERE w.id=work_order_id AND w.organization_id=hospital.maintenance_interventions.organization_id
        AND core.has_facility_department_access(w.organization_id,w.facility_id,w.department_id)));
CREATE POLICY maintenance_interventions_create ON hospital.maintenance_interventions
 FOR INSERT TO authenticated
 WITH CHECK (performed_by=auth.uid()
   AND core.has_org_permission(organization_id,'maintenance.work_order.execute')
   AND EXISTS (SELECT 1 FROM hospital.maintenance_work_orders w
      WHERE w.id=work_order_id AND w.organization_id=hospital.maintenance_interventions.organization_id
        AND core.has_facility_department_access(w.organization_id,w.facility_id,w.department_id)));

CREATE POLICY maintenance_events_read ON hospital.maintenance_events
 FOR SELECT TO authenticated
 USING (
   (core.has_org_permission(organization_id,'maintenance.read')
    AND core.has_facility_department_access(organization_id,facility_id,
      COALESCE((SELECT q.department_id FROM hospital.maintenance_requests q WHERE q.id=request_id),
               (SELECT w.department_id FROM hospital.maintenance_work_orders w WHERE w.id=work_order_id))))
   OR EXISTS (SELECT 1 FROM hospital.maintenance_requests q
      WHERE q.id=request_id AND q.organization_id=hospital.maintenance_events.organization_id
        AND q.requester_user_id=auth.uid()
        AND core.has_org_permission(q.organization_id,'maintenance.request.read_own'))
 );

CREATE POLICY it_support_tickets_read ON hospital.it_support_tickets
 FOR SELECT TO authenticated
 USING (
   (
     core.has_org_permission(organization_id,'it.support.ticket.manage')
     AND core.has_facility_department_access(organization_id,facility_id,department_id)
     AND (category<>'security_incident' OR core.has_org_permission(organization_id,'it.support.security_incident.read'))
   )
   OR
   (requester_user_id=auth.uid()
    AND core.has_org_permission(organization_id,'it.support.request.read_own')
    AND core.has_facility_department_access(organization_id,facility_id,department_id))
 );
CREATE POLICY it_support_tickets_create ON hospital.it_support_tickets
 FOR INSERT TO authenticated
 WITH CHECK (requester_user_id=auth.uid()
   AND core.has_org_permission(organization_id,'it.support.request.create')
   AND core.has_facility_department_access(organization_id,facility_id,department_id));
CREATE POLICY it_support_tickets_manage ON hospital.it_support_tickets
 FOR UPDATE TO authenticated
 USING (core.has_org_permission(organization_id,'it.support.ticket.manage')
   AND core.has_facility_department_access(organization_id,facility_id,department_id)
   AND (category<>'security_incident' OR core.has_org_permission(organization_id,'it.support.security_incident.read')))
 WITH CHECK (core.has_org_permission(organization_id,'it.support.ticket.manage')
   AND core.has_facility_department_access(organization_id,facility_id,department_id)
   AND (category<>'security_incident' OR core.has_org_permission(organization_id,'it.support.security_incident.read')));

CREATE POLICY it_support_messages_read ON hospital.it_support_messages
 FOR SELECT TO authenticated
 USING (
   EXISTS (
     SELECT 1 FROM hospital.it_support_tickets t
     WHERE t.id=ticket_id AND t.organization_id=hospital.it_support_messages.organization_id
       AND (
         (core.has_org_permission(t.organization_id,'it.support.ticket.manage')
          AND core.has_facility_department_access(t.organization_id,t.facility_id,t.department_id)
          AND (t.category<>'security_incident' OR core.has_org_permission(t.organization_id,'it.support.security_incident.read')))
         OR (t.requester_user_id=auth.uid() AND visibility='requester'
             AND core.has_org_permission(t.organization_id,'it.support.request.read_own'))
       )
   )
 );
CREATE POLICY it_support_messages_create ON hospital.it_support_messages
 FOR INSERT TO authenticated
 WITH CHECK (
   author_user_id=auth.uid()
   AND EXISTS (
     SELECT 1 FROM hospital.it_support_tickets t
     WHERE t.id=ticket_id AND t.organization_id=hospital.it_support_messages.organization_id
       AND (
         (t.requester_user_id=auth.uid() AND visibility='requester'
          AND core.has_org_permission(t.organization_id,'it.support.request.create'))
         OR (core.has_org_permission(t.organization_id,'it.support.ticket.manage')
             AND core.has_facility_department_access(t.organization_id,t.facility_id,t.department_id)
             AND (visibility<>'internal' OR core.has_org_permission(t.organization_id,'it.support.ticket.manage')))
       )
   )
 );

CREATE POLICY it_support_events_read ON hospital.it_support_events
 FOR SELECT TO authenticated
 USING (
   EXISTS (
     SELECT 1 FROM hospital.it_support_tickets t
     WHERE t.id=ticket_id AND t.organization_id=hospital.it_support_events.organization_id
       AND (
         (core.has_org_permission(t.organization_id,'it.support.ticket.manage')
          AND core.has_facility_department_access(t.organization_id,t.facility_id,t.department_id)
          AND (t.category<>'security_incident' OR core.has_org_permission(t.organization_id,'it.support.security_incident.read')))
         OR (t.requester_user_id=auth.uid()
             AND core.has_org_permission(t.organization_id,'it.support.request.read_own'))
       )
   )
 );

CREATE POLICY it_support_sla_read ON hospital.it_support_sla_policies
 FOR SELECT TO authenticated
 USING (core.has_org_permission(organization_id,'it.support.sla.manage'));
CREATE POLICY it_support_sla_manage ON hospital.it_support_sla_policies
 FOR ALL TO authenticated
 USING (core.has_org_permission(organization_id,'it.support.sla.manage'))
 WITH CHECK (core.has_org_permission(organization_id,'it.support.sla.manage'));

GRANT USAGE ON SCHEMA hospital TO authenticated;
GRANT SELECT, INSERT, UPDATE ON hospital.maintenance_requests TO authenticated;
GRANT SELECT, INSERT, UPDATE ON hospital.maintenance_work_orders TO authenticated;
GRANT SELECT, INSERT ON hospital.maintenance_interventions TO authenticated;
GRANT SELECT ON hospital.maintenance_events TO authenticated;
GRANT SELECT, INSERT, UPDATE ON hospital.it_support_tickets TO authenticated;
GRANT SELECT, INSERT ON hospital.it_support_messages TO authenticated;
GRANT SELECT ON hospital.it_support_events TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON hospital.it_support_sla_policies TO authenticated;

-- Updated timestamps are server-controlled for mutable operational records.
CREATE OR REPLACE FUNCTION hospital.touch_operational_updated_at()
RETURNS trigger LANGUAGE plpgsql SET search_path TO 'pg_catalog'
AS $$ BEGIN NEW.updated_at := now(); RETURN NEW; END; $$;
REVOKE ALL ON FUNCTION hospital.touch_operational_updated_at() FROM PUBLIC, anon, authenticated;

CREATE TRIGGER maintenance_requests_touch_updated_at
 BEFORE UPDATE ON hospital.maintenance_requests
 FOR EACH ROW EXECUTE FUNCTION hospital.touch_operational_updated_at();
CREATE TRIGGER maintenance_work_orders_touch_updated_at
 BEFORE UPDATE ON hospital.maintenance_work_orders
 FOR EACH ROW EXECUTE FUNCTION hospital.touch_operational_updated_at();
CREATE TRIGGER it_support_tickets_touch_updated_at
 BEFORE UPDATE ON hospital.it_support_tickets
 FOR EACH ROW EXECUTE FUNCTION hospital.touch_operational_updated_at();
CREATE TRIGGER it_support_sla_touch_updated_at
 BEFORE UPDATE ON hospital.it_support_sla_policies
 FOR EACH ROW EXECUTE FUNCTION hospital.touch_operational_updated_at();

-- SLA due dates use elapsed minutes in this foundation. Business calendars/holidays
-- will be added after each institution defines its support schedule.
CREATE OR REPLACE FUNCTION hospital.apply_it_support_sla()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'pg_catalog','hospital'
AS $$
DECLARE v_policy hospital.it_support_sla_policies%ROWTYPE;
BEGIN
 SELECT * INTO v_policy
 FROM hospital.it_support_sla_policies
 WHERE organization_id=NEW.organization_id
   AND priority=NEW.priority AND active=true;
 IF FOUND THEN
   NEW.response_due_at := NEW.created_at + make_interval(mins => v_policy.response_minutes);
   NEW.resolution_due_at := NEW.created_at + make_interval(mins => v_policy.resolution_minutes);
 END IF;
 RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION hospital.apply_it_support_sla() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER it_support_tickets_apply_sla
 BEFORE INSERT ON hospital.it_support_tickets
 FOR EACH ROW EXECUTE FUNCTION hospital.apply_it_support_sla();

-- Event and central audit records are written by database triggers, never by the browser.
CREATE OR REPLACE FUNCTION hospital.capture_maintenance_request_event()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO ''
AS $$
DECLARE v_type text; v_from text;
BEGIN
 v_type := CASE WHEN TG_OP='INSERT' THEN 'request_created' ELSE 'request_updated' END;
 v_from := CASE WHEN TG_OP='UPDATE' THEN OLD.status ELSE NULL END;
 INSERT INTO hospital.maintenance_events
   (organization_id,facility_id,request_id,event_type,from_status,to_status,actor_user_id,metadata)
 VALUES
   (NEW.organization_id,NEW.facility_id,NEW.id,v_type,v_from,NEW.status,auth.uid(),
    jsonb_build_object('request_code',NEW.request_code));
 INSERT INTO audit.audit_events
   (organization_id,facility_id,actor_user_id,event_type,action,resource_type,resource_id,metadata)
 VALUES
   (NEW.organization_id,NEW.facility_id,auth.uid(),'maintenance',v_type,'maintenance_request',NEW.id,
    jsonb_build_object('status',NEW.status,'request_code',NEW.request_code));
 RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION hospital.capture_maintenance_request_event() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER maintenance_requests_capture_event
 AFTER INSERT OR UPDATE ON hospital.maintenance_requests
 FOR EACH ROW EXECUTE FUNCTION hospital.capture_maintenance_request_event();

CREATE OR REPLACE FUNCTION hospital.capture_maintenance_work_order_event()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO ''
AS $$
DECLARE v_type text; v_from text;
BEGIN
 v_type := CASE WHEN TG_OP='INSERT' THEN 'work_order_created' ELSE 'work_order_updated' END;
 v_from := CASE WHEN TG_OP='UPDATE' THEN OLD.status ELSE NULL END;
 INSERT INTO hospital.maintenance_events
   (organization_id,facility_id,request_id,work_order_id,event_type,from_status,to_status,actor_user_id,metadata)
 VALUES
   (NEW.organization_id,NEW.facility_id,NEW.request_id,NEW.id,v_type,v_from,NEW.status,auth.uid(),
    jsonb_build_object('order_code',NEW.order_code,'assigned_to',NEW.assigned_to));
 INSERT INTO audit.audit_events
   (organization_id,facility_id,actor_user_id,event_type,action,resource_type,resource_id,metadata)
 VALUES
   (NEW.organization_id,NEW.facility_id,auth.uid(),'maintenance',v_type,'maintenance_work_order',NEW.id,
    jsonb_build_object('status',NEW.status,'order_code',NEW.order_code));
 RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION hospital.capture_maintenance_work_order_event() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER maintenance_work_orders_capture_event
 AFTER INSERT OR UPDATE ON hospital.maintenance_work_orders
 FOR EACH ROW EXECUTE FUNCTION hospital.capture_maintenance_work_order_event();

CREATE OR REPLACE FUNCTION hospital.capture_it_support_ticket_event()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO ''
AS $$
DECLARE v_type text; v_from text;
BEGIN
 v_type := CASE WHEN TG_OP='INSERT' THEN 'ticket_created' ELSE 'ticket_updated' END;
 v_from := CASE WHEN TG_OP='UPDATE' THEN OLD.status ELSE NULL END;
 INSERT INTO hospital.it_support_events
   (organization_id,facility_id,ticket_id,event_type,from_status,to_status,actor_user_id,metadata)
 VALUES
   (NEW.organization_id,NEW.facility_id,NEW.id,v_type,v_from,NEW.status,auth.uid(),
    jsonb_build_object('ticket_code',NEW.ticket_code,'assigned_to',NEW.assigned_to));
 INSERT INTO audit.audit_events
   (organization_id,facility_id,actor_user_id,event_type,action,resource_type,resource_id,metadata)
 VALUES
   (NEW.organization_id,NEW.facility_id,auth.uid(),'it_support',v_type,'it_support_ticket',NEW.id,
    jsonb_build_object('status',NEW.status,'ticket_code',NEW.ticket_code,'category',NEW.category));
 RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION hospital.capture_it_support_ticket_event() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER it_support_tickets_capture_event
 AFTER INSERT OR UPDATE ON hospital.it_support_tickets
 FOR EACH ROW EXECUTE FUNCTION hospital.capture_it_support_ticket_event();

-- Append-only operational history and conversations.
CREATE OR REPLACE FUNCTION hospital.prevent_operational_history_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path TO 'pg_catalog'
AS $$ BEGIN RAISE EXCEPTION 'Este histórico é imutável; registe um novo evento.'; END; $$;
REVOKE ALL ON FUNCTION hospital.prevent_operational_history_mutation() FROM PUBLIC, anon, authenticated;

CREATE TRIGGER maintenance_interventions_immutable
 BEFORE UPDATE OR DELETE ON hospital.maintenance_interventions
 FOR EACH ROW EXECUTE FUNCTION hospital.prevent_operational_history_mutation();
CREATE TRIGGER maintenance_events_immutable
 BEFORE UPDATE OR DELETE ON hospital.maintenance_events
 FOR EACH ROW EXECUTE FUNCTION hospital.prevent_operational_history_mutation();
CREATE TRIGGER it_support_messages_immutable
 BEFORE UPDATE OR DELETE ON hospital.it_support_messages
 FOR EACH ROW EXECUTE FUNCTION hospital.prevent_operational_history_mutation();
CREATE TRIGGER it_support_events_immutable
 BEFORE UPDATE OR DELETE ON hospital.it_support_events
 FOR EACH ROW EXECUTE FUNCTION hospital.prevent_operational_history_mutation();
