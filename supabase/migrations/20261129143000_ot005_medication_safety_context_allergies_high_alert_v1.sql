-- OT-005 medication safety context: patient allergies + high-alert prescribed medicines.
-- Read-only, tenant-scoped through security-invoker base-table policies.
CREATE OR REPLACE VIEW hospital.v_nursing_medication_safety_context
WITH (security_invoker = true)
AS
SELECT a.organization_id,a.patient_id,'allergy'::text AS alert_type,
 a.allergen AS alert_label,a.allergen_category,a.reaction,a.severity,a.verification_status,
 a.clinical_status,NULL::uuid AS prescription_id,NULL::text AS prescription_number,
 NULL::uuid AS medication_id,NULL::text AS medication_name,NULL::text AS medication_strength,
 NULL::text AS prescribed_dose,NULL::text AS prescribed_route,false AS is_high_alert
FROM patient.allergies a
WHERE a.clinical_status='active' AND a.verification_status<>'refuted'
UNION ALL
SELECT p.organization_id,p.patient_id,'high_alert_medication'::text AS alert_type,
 m.generic_name AS alert_label,NULL::text AS allergen_category,NULL::text AS reaction,
 'unknown'::text AS severity,'not_applicable'::text AS verification_status,p.status AS clinical_status,
 p.id AS prescription_id,p.prescription_number,m.id AS medication_id,m.generic_name AS medication_name,
 m.strength AS medication_strength,pi.dose AS prescribed_dose,pi.route AS prescribed_route,true AS is_high_alert
FROM pharmacy.prescriptions p
JOIN pharmacy.prescription_items pi ON pi.prescription_id=p.id AND pi.organization_id=p.organization_id
JOIN pharmacy.medications m ON m.id=pi.medication_id AND m.organization_id=p.organization_id
WHERE p.status IN ('active','partially_dispensed')
 AND pi.status IN ('active','partially_dispensed') AND m.is_high_alert=true;
GRANT SELECT ON hospital.v_nursing_medication_safety_context TO authenticated;
CREATE INDEX IF NOT EXISTS patient_allergies_org_patient_active_idx
 ON patient.allergies (organization_id,patient_id,clinical_status,verification_status);
