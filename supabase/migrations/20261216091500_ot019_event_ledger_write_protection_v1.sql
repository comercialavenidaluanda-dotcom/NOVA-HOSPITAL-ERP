-- OT-019: keep the patrimonial event ledger write-only through trusted triggers.
-- Classify physical inventory updates as inventoried rather than generic updates.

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
    INSERT INTO hospital.fixed_asset_events (
      organization_id, facility_id, asset_id, event_type,
      new_value, event_note, actor_user_id
    ) VALUES (
      NEW.organization_id, NEW.facility_id, NEW.id, 'registered',
      to_jsonb(NEW), 'Registo inicial do bem patrimonial.', auth.uid()
    );
    RETURN NEW;
  END IF;

  IF NEW.operational_status = 'disposed' THEN
    v_event_type := 'disposed';
  ELSIF NEW.operational_status = 'written_off' THEN
    v_event_type := 'written_off';
  ELSIF NEW.last_inventory_at IS DISTINCT FROM OLD.last_inventory_at THEN
    v_event_type := 'inventoried';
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
    to_jsonb(OLD), to_jsonb(NEW),
    CASE WHEN v_event_type = 'inventoried'
      THEN 'Verificação física do bem registada.'
      ELSE 'Alteração automática do registo patrimonial.'
    END,
    auth.uid()
  );
  RETURN NEW;
END;
$function$;

-- Only trusted SECURITY DEFINER triggers may append to the event ledger.
DROP POLICY IF EXISTS fixed_asset_events_insert ON hospital.fixed_asset_events;
REVOKE INSERT ON TABLE hospital.fixed_asset_events FROM authenticated;