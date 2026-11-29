-- OT-005 follow-up: record destination receipt as a first-class inpatient event.
ALTER TABLE hospital.inpatient_events
  DROP CONSTRAINT IF EXISTS inpatient_events_event_type_check;
ALTER TABLE hospital.inpatient_events
  ADD CONSTRAINT inpatient_events_event_type_check
  CHECK (event_type = ANY (ARRAY[
    'admitted','bed_assigned','transferred','discharged','cancelled',
    'clinical_update','transfer_received'
  ]));

-- Destination staff retain read access to transfer history after acknowledgement.
DROP POLICY IF EXISTS inpatient_movements_read_destination ON hospital.inpatient_bed_movements;
CREATE POLICY inpatient_movements_read_destination
ON hospital.inpatient_bed_movements
FOR SELECT TO authenticated
USING (
  core.has_org_permission(organization_id, 'hospital.inpatient.read')
  AND core.has_facility_department_access(organization_id, to_facility_id, to_department_id)
);
