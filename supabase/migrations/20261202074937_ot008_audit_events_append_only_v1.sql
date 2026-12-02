-- OT-008: make the central audit trail append-only.
-- Existing read access remains governed by audit_events_read_auditor.
-- Application writes remain server-side through the service_role boundary.

CREATE OR REPLACE FUNCTION audit.prevent_audit_event_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $function$
BEGIN
  RAISE EXCEPTION 'O registo de auditoria é imutável; UPDATE e DELETE não são permitidos.'
    USING ERRCODE = '42501';
END;
$function$;

REVOKE ALL ON FUNCTION audit.prevent_audit_event_mutation() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS audit_events_append_only_guard ON audit.audit_events;
CREATE TRIGGER audit_events_append_only_guard
BEFORE UPDATE OR DELETE ON audit.audit_events
FOR EACH ROW
EXECUTE FUNCTION audit.prevent_audit_event_mutation();

REVOKE UPDATE, DELETE, TRUNCATE ON TABLE audit.audit_events FROM service_role;
