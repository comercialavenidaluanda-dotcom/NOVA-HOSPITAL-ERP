-- Permit nursing staff to see allergies only for patients with an active inpatient admission.
-- Existing clinical.read / clinical.notes.read access remains unchanged.
DROP POLICY IF EXISTS patient_allergies_read ON patient.allergies;
CREATE POLICY patient_allergies_read
ON patient.allergies
FOR SELECT
TO authenticated
USING (
  core.has_org_permission(organization_id,'clinical.read')
  OR core.has_org_permission(organization_id,'clinical.notes.read')
  OR (
    core.has_org_permission(organization_id,'hospital.nursing.read')
    AND EXISTS (
      SELECT 1
      FROM hospital.inpatient_admissions ia
      WHERE ia.organization_id = patient.allergies.organization_id
        AND ia.patient_id = patient.allergies.patient_id
        AND ia.status = 'admitted'
    )
  )
);
