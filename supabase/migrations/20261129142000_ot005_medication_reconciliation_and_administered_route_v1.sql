-- NOVA HOSPITAL ERP | OT-005
-- Persist administered route and provide a read-only prescription/dispense/MAR reconciliation.
-- Additive and non-destructive. Quantities dispensed are never equated to doses administered.

ALTER TABLE hospital.nursing_medication_administrations
  ADD COLUMN IF NOT EXISTS route text;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'hospital.nursing_medication_administrations'::regclass
      AND conname = 'nursing_mar_route_length'
  ) THEN
    ALTER TABLE hospital.nursing_medication_administrations
      ADD CONSTRAINT nursing_mar_route_length
      CHECK (route IS NULL OR length(trim(route)) BETWEEN 1 AND 80) NOT VALID;
  END IF;
END $$;

CREATE OR REPLACE VIEW hospital.v_medication_reconciliation
WITH (security_invoker = true)
AS
SELECT
  p.organization_id, p.facility_id, p.patient_id,
  p.id AS prescription_id, p.prescription_number, p.status AS prescription_status,
  pi.id AS prescription_item_id, pi.medication_id,
  m.generic_name, m.strength, pi.dose, pi.route AS prescribed_route, pi.frequency,
  pi.quantity_prescribed, pi.quantity_dispensed AS prescription_quantity_dispensed,
  COALESCE(d.dispensed_quantity, 0::numeric) AS completed_dispense_quantity,
  COALESCE(n.administration_events, 0::bigint) AS administration_events,
  COALESCE(n.administered_events, 0::bigint) AS administered_events,
  COALESCE(n.omitted_events, 0::bigint) AS omitted_events,
  COALESCE(n.refused_events, 0::bigint) AS refused_events,
  COALESCE(n.held_events, 0::bigint) AS held_events,
  COALESCE(n.unavailable_events, 0::bigint) AS unavailable_events,
  n.last_administration_at
FROM pharmacy.prescriptions p
JOIN pharmacy.prescription_items pi
  ON pi.prescription_id = p.id AND pi.organization_id = p.organization_id
JOIN pharmacy.medications m
  ON m.id = pi.medication_id AND m.organization_id = p.organization_id
LEFT JOIN LATERAL (
  SELECT sum(di.quantity)::numeric AS dispensed_quantity
  FROM pharmacy.dispense_items di
  JOIN pharmacy.dispenses dh ON dh.id = di.dispense_id
  WHERE di.prescription_item_id = pi.id
    AND di.organization_id = p.organization_id
    AND dh.organization_id = p.organization_id
    AND dh.facility_id = p.facility_id
    AND dh.patient_id = p.patient_id
    AND dh.status = 'completed'
) d ON true
LEFT JOIN LATERAL (
  SELECT
    count(*)::bigint AS administration_events,
    count(*) FILTER (WHERE ma.status = 'administered')::bigint AS administered_events,
    count(*) FILTER (WHERE ma.status = 'omitted')::bigint AS omitted_events,
    count(*) FILTER (WHERE ma.status = 'refused')::bigint AS refused_events,
    count(*) FILTER (WHERE ma.status = 'held')::bigint AS held_events,
    count(*) FILTER (WHERE ma.status = 'unavailable')::bigint AS unavailable_events,
    max(ma.administered_at) AS last_administration_at
  FROM hospital.nursing_medication_administrations ma
  WHERE ma.prescription_item_id = pi.id
    AND ma.prescription_id = p.id
    AND ma.organization_id = p.organization_id
    AND ma.facility_id = p.facility_id
    AND ma.patient_id = p.patient_id
) n ON true;

GRANT SELECT ON hospital.v_medication_reconciliation TO authenticated;

CREATE INDEX IF NOT EXISTS nursing_mar_org_item_status_idx
  ON hospital.nursing_medication_administrations
  (organization_id, prescription_item_id, status, administered_at DESC);
