-- OT-005 | Medication dose exception and delay alerts, based only on explicit MAR schedules.
CREATE OR REPLACE VIEW hospital.v_nursing_medication_alerts
WITH (security_invoker=true) AS
SELECT
 ma.id AS administration_event_id,
 ma.organization_id,ma.facility_id,ma.department_id,ma.admission_id,ma.patient_id,
 ma.prescription_id,ma.prescription_item_id,ma.medication_id,
 p.prescription_number,m.generic_name,m.strength,pi.dose AS prescribed_dose,
 ma.dose_administered,pi.route AS prescribed_route,ma.route AS administered_route,
 ma.scheduled_for,ma.administered_at,ma.status,ma.reason,ma.notes,ma.recorded_by,
 CASE
  WHEN ma.status='administered' AND ma.scheduled_for IS NOT NULL
   AND ma.administered_at > ma.scheduled_for + interval '30 minutes' THEN 'late_administration'
  WHEN ma.status='omitted' THEN 'omitted'
  WHEN ma.status='refused' THEN 'refused'
  WHEN ma.status='held' THEN 'held'
  WHEN ma.status='unavailable' THEN 'unavailable'
  ELSE NULL
 END AS alert_type,
 CASE
  WHEN ma.status='administered' AND ma.scheduled_for IS NOT NULL
   AND ma.administered_at > ma.scheduled_for + interval '30 minutes' THEN 'Administração registada com atraso superior a 30 minutos'
  WHEN ma.status='omitted' THEN 'Dose não administrada'
  WHEN ma.status='refused' THEN 'Dose recusada pelo paciente'
  WHEN ma.status='held' THEN 'Dose suspensa / retida'
  WHEN ma.status='unavailable' THEN 'Medicamento indisponível'
  ELSE NULL
 END AS alert_label,
 CASE WHEN ma.status='administered' THEN 'informational' ELSE 'action_required' END AS alert_priority,
 GREATEST(ma.administered_at,COALESCE(ma.scheduled_for,ma.administered_at)) AS alert_at
FROM hospital.nursing_medication_administrations ma
JOIN hospital.inpatient_admissions ia
 ON ia.id=ma.admission_id AND ia.organization_id=ma.organization_id
 AND ia.facility_id=ma.facility_id AND ia.patient_id=ma.patient_id
JOIN pharmacy.prescriptions p
 ON p.id=ma.prescription_id AND p.organization_id=ma.organization_id
 AND p.facility_id=ma.facility_id AND p.patient_id=ma.patient_id
JOIN pharmacy.prescription_items pi
 ON pi.id=ma.prescription_item_id AND pi.prescription_id=p.id
 AND pi.organization_id=p.organization_id AND pi.medication_id=ma.medication_id
JOIN pharmacy.medications m
 ON m.id=ma.medication_id AND m.organization_id=ma.organization_id
WHERE ma.status IN ('omitted','refused','held','unavailable')
 OR (ma.status='administered' AND ma.scheduled_for IS NOT NULL
     AND ma.administered_at > ma.scheduled_for + interval '30 minutes');

GRANT SELECT ON hospital.v_nursing_medication_alerts TO authenticated;
CREATE INDEX IF NOT EXISTS nursing_mar_schedule_alert_idx
 ON hospital.nursing_medication_administrations
 (organization_id,facility_id,admission_id,scheduled_for,status);
