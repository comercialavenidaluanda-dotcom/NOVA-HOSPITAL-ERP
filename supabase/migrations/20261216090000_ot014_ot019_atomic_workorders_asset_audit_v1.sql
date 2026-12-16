-- OT-014 / OT-019: atomic work-order conversion and immutable asset history.
-- Additive, tenant-scoped and reversible only through a reviewed follow-up migration.
-- No operational records are deleted or rewritten.

CREATE OR REPLACE FUNCTION hospital.convert_maintenance_request_to_work_order(
  p_request_id uuid,
  p_due_at timestamptz DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_request hospital.maintenance_requests%ROWTYPE;
  v_order_id uuid;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sessão autenticada obrigatória.' USING ERRCODE = '28000';
  END IF;

  SELECT *
    INTO v_request
    FROM hospital.maintenance_requests
   WHERE id = p_request_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pedido de manutenção não encontrado.' USING ERRCODE = 'P0002';
  END IF;

  IF NOT core.has_org_permission(v_request.organization_id, 'maintenance.work_order.assign')
     OR NOT core.has_facility_department_access(
       v_request.organization_id, v_request.facility_id, v_request.department_id
     ) THEN
    RAISE EXCEPTION 'Sem autorização para criar uma ordem nesta unidade/departamento.'
      USING ERRCODE = '42501';
  END IF;

  SELECT id INTO v_order_id
    FROM hospital.maintenance_work_orders
   WHERE request_id = v_request.id
     AND organization_id = v_request.organization_id
     AND facility_id = v_request.facility_id;

  IF FOUND THEN
    IF v_request.status <> 'converted' THEN
      UPDATE hospital.maintenance_requests
         SET status = 'converted'
       WHERE id = v_request.id;
    END IF;
    RETURN v_order_id;
  END IF;

  IF v_request.status NOT IN ('submitted', 'triage', 'approved') THEN
    RAISE EXCEPTION 'O pedido não está num estado que permita criar ordem de serviço.'
      USING ERRCODE = '55000';
  END IF;

  INSERT INTO hospital.maintenance_work_orders (
    organization_id, facility_id, department_id, request_id,
    priority, status, due_at, created_by
  ) VALUES (
    v_request.organization_id, v_request.facility_id, v_request.department_id,
    v_request.id, v_request.priority, 'approved', p_due_at, auth.uid()
  )
  RETURNING id INTO v_order_id;

  UPDATE hospital.maintenance_requests
     SET status = 'converted'
   WHERE id = v_request.id;

  RETURN v_order_id;
END;
$function$;

REVOKE ALL ON FUNCTION hospital.convert_maintenance_request_to_work_order(uuid, timestamptz) FROM PUBLIC;
REVOKE ALL ON FUNCTION hospital.convert_maintenance_request_to_work_order(uuid, timestamptz) FROM anon;
GRANT EXECUTE ON FUNCTION hospital.convert_maintenance_request_to_work_order(uuid, timestamptz) TO authenticated;

-- Physical deletion is not a valid asset lifecycle operation. Use disposal/write-off
-- status and retain assignments/events for auditability.
DROP POLICY IF EXISTS fixed_assets_delete ON hospital.fixed_assets;
REVOKE DELETE ON TABLE hospital.fixed_assets FROM authenticated;

-- Replace the previous ALL policy with explicit create/update policies.
DROP POLICY IF EXISTS fixed_asset_assignments_manage ON hospital.fixed_asset_assignments;
CREATE POLICY fixed_asset_assignments_insert
  ON hospital.fixed_asset_assignments
  FOR INSERT TO authenticated
  WITH CHECK (core.has_org_permission(organization_id, 'maintenance.asset.manage'));
CREATE POLICY fixed_asset_assignments_update
  ON hospital.fixed_asset_assignments
  FOR UPDATE TO authenticated
  USING (core.has_org_permission(organization_id, 'maintenance.asset.manage'))
  WITH CHECK (core.has_org_permission(organization_id, 'maintenance.asset.manage'));
REVOKE DELETE ON TABLE hospital.fixed_asset_assignments FROM authenticated;

-- Automatically capture asset and custody changes in the existing event ledger.
CREATE OR REPLACE FUNCTION hospital.capture_fixed_asset_event()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_event_type text;
BEGIN
  IF TG_OP = 'INSERT' THEN
    v_event_type := 'registered';
    INSERT INTO hospital.fixed_asset_events (
      organization_id, facility_id, asset_id, event_type,
      new_value, event_note, actor_user_id
    ) VALUES (
      NEW.organization_id, NEW.facility_id, NEW.id, v_event_type,
      to_jsonb(NEW), 'Registo inicial do bem patrimonial.', auth.uid()
    );
    RETURN NEW;
  END IF;

  IF NEW.operational_status = 'disposed' THEN
    v_event_type := 'disposed';
  ELSIF NEW.operational_status = 'written_off' THEN
    v_event_type := 'written_off';
  ELSIF NEW.asset_condition IS DISTINCT FROM OLD.asset_condition THEN
    v_event_type := 'condition_changed';
  ELSIF NEW.facility_id IS DISTINCT FROM OLD.facility_id THEN
    v_event_type := 'transferred';
  ELSE
    v_event_type := 'updated';
  END IF;

  INSERT INTO hospital.fixed_asset_events (
    organization_id, facility_id, asset_id, event_type,
    previous_value, new_value, event_note, actor_user_id
  ) VALUES (
    NEW.organization_id, NEW.facility_id, NEW.id, v_event_type,
    to_jsonb(OLD), to_jsonb(NEW), 'Alteração automática do registo patrimonial.', auth.uid()
  );
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION hospital.capture_fixed_asset_assignment_event()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_event_type text;
BEGIN
  IF TG_OP = 'INSERT' THEN
    v_event_type := 'assigned';
    INSERT INTO hospital.fixed_asset_events (
      organization_id, facility_id, asset_id, event_type,
      new_value, event_note, actor_user_id
    ) VALUES (
      NEW.organization_id, NEW.facility_id, NEW.asset_id, v_event_type,
      to_jsonb(NEW), 'Afectação/custódia registada.', auth.uid()
    );
    RETURN NEW;
  END IF;

  IF OLD.returned_at IS NULL AND NEW.returned_at IS NOT NULL THEN
    v_event_type := 'returned';
  ELSE
    v_event_type := 'assigned';
  END IF;

  INSERT INTO hospital.fixed_asset_events (
    organization_id, facility_id, asset_id, event_type,
    previous_value, new_value, event_note, actor_user_id
  ) VALUES (
    NEW.organization_id, NEW.facility_id, NEW.asset_id, v_event_type,
    to_jsonb(OLD), to_jsonb(NEW),
    CASE WHEN v_event_type = 'returned'
      THEN 'Devolução de bem registada.'
      ELSE 'Afectação/custódia actualizada.'
    END,
    auth.uid()
  );
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION hospital.prevent_fixed_asset_event_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  RAISE EXCEPTION 'O histórico patrimonial é imutável; registe um novo evento correctivo.'
    USING ERRCODE = '55000';
END;
$function$;

DROP TRIGGER IF EXISTS fixed_assets_capture_event ON hospital.fixed_assets;
CREATE TRIGGER fixed_assets_capture_event
  AFTER INSERT OR UPDATE ON hospital.fixed_assets
  FOR EACH ROW EXECUTE FUNCTION hospital.capture_fixed_asset_event();

DROP TRIGGER IF EXISTS fixed_asset_assignments_capture_event ON hospital.fixed_asset_assignments;
CREATE TRIGGER fixed_asset_assignments_capture_event
  AFTER INSERT OR UPDATE ON hospital.fixed_asset_assignments
  FOR EACH ROW EXECUTE FUNCTION hospital.capture_fixed_asset_assignment_event();

DROP TRIGGER IF EXISTS fixed_asset_events_immutable ON hospital.fixed_asset_events;
CREATE TRIGGER fixed_asset_events_immutable
  BEFORE UPDATE OR DELETE ON hospital.fixed_asset_events
  FOR EACH ROW EXECUTE FUNCTION hospital.prevent_fixed_asset_event_mutation();

REVOKE ALL ON FUNCTION hospital.capture_fixed_asset_event() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION hospital.capture_fixed_asset_assignment_event() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION hospital.prevent_fixed_asset_event_mutation() FROM PUBLIC, anon, authenticated;
