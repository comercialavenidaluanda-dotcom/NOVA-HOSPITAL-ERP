-- Prevent authenticated users from marking an analyzer interface connected.
-- Only the trusted integration gateway (service role, no end-user JWT) may set this state.
CREATE OR REPLACE FUNCTION clinical.guard_diagnostic_interface_connection_state()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO 'pg_catalog'
AS $$
BEGIN
  IF auth.uid() IS NOT NULL
     AND NEW.integration_status = 'connected'
     AND (TG_OP = 'INSERT' OR OLD.integration_status IS DISTINCT FROM NEW.integration_status) THEN
    RAISE EXCEPTION 'O estado Ligado só pode ser confirmado pelo gateway de integração após comunicação real.'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION clinical.guard_diagnostic_interface_connection_state() FROM PUBLIC;
CREATE TRIGGER diagnostic_interface_connection_state_guard
BEFORE INSERT OR UPDATE OF integration_status
ON clinical.diagnostic_equipment_interfaces
FOR EACH ROW EXECUTE FUNCTION clinical.guard_diagnostic_interface_connection_state();