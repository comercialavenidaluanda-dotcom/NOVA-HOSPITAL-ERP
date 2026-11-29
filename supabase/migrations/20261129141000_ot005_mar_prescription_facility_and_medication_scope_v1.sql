-- NOVA HOSPITAL ERP | OT-005
-- Medication Administration Record (MAR): tenant/facility/patient integrity hardening.
-- Additive policy replacement only. No clinical data is changed.

DROP POLICY IF EXISTS nursing_mar_insert_scoped ON hospital.nursing_medication_administrations;
CREATE POLICY nursing_mar_insert_scoped
ON hospital.nursing_medication_administrations
FOR INSERT TO authenticated
WITH CHECK (
  recorded_by = (select auth.uid())
  AND core.has_org_permission(organization_id, 'hospital.nursing.write')
  AND core.has_facility_department_access(organization_id, facility_id, department_id)
  AND EXISTS (
    SELECT 1 FROM hospital.inpatient_admissions a
    WHERE a.id = nursing_medication_administrations.admission_id
      AND a.organization_id = nursing_medication_administrations.organization_id
      AND a.facility_id = nursing_medication_administrations.facility_id
      AND a.department_id IS NOT DISTINCT FROM nursing_medication_administrations.department_id
      AND a.patient_id = nursing_medication_administrations.patient_id
      AND a.status = 'admitted'
  )
  AND EXISTS (
    SELECT 1
    FROM pharmacy.prescriptions p
    JOIN pharmacy.prescription_items pi ON pi.prescription_id = p.id
    JOIN pharmacy.medications m ON m.id = pi.medication_id
    WHERE p.id = nursing_medication_administrations.prescription_id
      AND pi.id = nursing_medication_administrations.prescription_item_id
      AND p.organization_id = nursing_medication_administrations.organization_id
      AND p.facility_id = nursing_medication_administrations.facility_id
      AND p.patient_id = nursing_medication_administrations.patient_id
      AND pi.organization_id = nursing_medication_administrations.organization_id
      AND pi.medication_id = nursing_medication_administrations.medication_id
      AND m.organization_id = nursing_medication_administrations.organization_id
      AND p.status IN ('active', 'partially_dispensed')
      AND pi.status IN ('active', 'partially_dispensed')
  )
);

DROP POLICY IF EXISTS nursing_mar_read_scoped ON hospital.nursing_medication_administrations;
CREATE POLICY nursing_mar_read_scoped
ON hospital.nursing_medication_administrations
FOR SELECT TO authenticated
USING (
  core.has_org_permission(organization_id, 'hospital.nursing.read')
  AND core.has_facility_department_access(organization_id, facility_id, department_id)
  AND EXISTS (
    SELECT 1 FROM hospital.inpatient_admissions a
    WHERE a.id = nursing_medication_administrations.admission_id
      AND a.organization_id = nursing_medication_administrations.organization_id
      AND a.facility_id = nursing_medication_administrations.facility_id
      AND a.department_id IS NOT DISTINCT FROM nursing_medication_administrations.department_id
      AND a.patient_id = nursing_medication_administrations.patient_id
  )
  AND EXISTS (
    SELECT 1
    FROM pharmacy.prescriptions p
    JOIN pharmacy.prescription_items pi ON pi.prescription_id = p.id
    JOIN pharmacy.medications m ON m.id = pi.medication_id
    WHERE p.id = nursing_medication_administrations.prescription_id
      AND pi.id = nursing_medication_administrations.prescription_item_id
      AND p.organization_id = nursing_medication_administrations.organization_id
      AND p.facility_id = nursing_medication_administrations.facility_id
      AND p.patient_id = nursing_medication_administrations.patient_id
      AND pi.organization_id = nursing_medication_administrations.organization_id
      AND pi.medication_id = nursing_medication_administrations.medication_id
      AND m.organization_id = nursing_medication_administrations.organization_id
  )
);

-- Append-only clinical record: intentionally no UPDATE/DELETE policies.
