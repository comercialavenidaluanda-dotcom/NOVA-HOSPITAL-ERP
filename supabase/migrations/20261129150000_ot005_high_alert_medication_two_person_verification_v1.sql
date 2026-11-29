-- OT-005 | Two-person verification for high-alert medication administrations.
CREATE TABLE IF NOT EXISTS hospital.nursing_mar_double_verifications (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL REFERENCES core.organizations(id),
 facility_id uuid NOT NULL REFERENCES core.facilities(id),
 department_id uuid,
 admission_id uuid NOT NULL REFERENCES hospital.inpatient_admissions(id),
 patient_id uuid NOT NULL REFERENCES patient.records(id),
 prescription_id uuid NOT NULL REFERENCES pharmacy.prescriptions(id),
 prescription_item_id uuid NOT NULL REFERENCES pharmacy.prescription_items(id),
 medication_id uuid NOT NULL REFERENCES pharmacy.medications(id),
 verified_dose text NOT NULL CHECK (length(trim(verified_dose)) BETWEEN 1 AND 120),
 verified_route text NOT NULL CHECK (length(trim(verified_route)) BETWEEN 1 AND 80),
 verifier_user_id uuid NOT NULL REFERENCES auth.users(id),
 verified_at timestamptz NOT NULL DEFAULT now(),
 consumed_at timestamptz,
 consumed_by uuid REFERENCES auth.users(id),
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS nursing_mar_double_verification_scope_idx
 ON hospital.nursing_mar_double_verifications
 (organization_id,facility_id,admission_id,prescription_item_id,verified_at DESC);
ALTER TABLE hospital.nursing_mar_double_verifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE hospital.nursing_mar_double_verifications FORCE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS nursing_mar_double_verification_read ON hospital.nursing_mar_double_verifications;
CREATE POLICY nursing_mar_double_verification_read ON hospital.nursing_mar_double_verifications
 FOR SELECT TO authenticated USING (
  core.has_org_permission(organization_id,'hospital.nursing.read')
  AND core.has_facility_department_access(organization_id,facility_id,department_id)
 );
DROP POLICY IF EXISTS nursing_mar_double_verification_insert ON hospital.nursing_mar_double_verifications;
CREATE POLICY nursing_mar_double_verification_insert ON hospital.nursing_mar_double_verifications
 FOR INSERT TO authenticated WITH CHECK (
  verifier_user_id=auth.uid()
  AND core.has_org_permission(organization_id,'hospital.nursing.write')
  AND core.has_facility_department_access(organization_id,facility_id,department_id)
  AND EXISTS (SELECT 1 FROM hospital.professionals prof
   WHERE prof.user_id=auth.uid() AND prof.organization_id=nursing_mar_double_verifications.organization_id
    AND prof.facility_id=nursing_mar_double_verifications.facility_id
    AND prof.status='active' AND prof.professional_type='nurse')
  AND EXISTS (SELECT 1 FROM hospital.inpatient_admissions ia
   WHERE ia.id=nursing_mar_double_verifications.admission_id
    AND ia.organization_id=nursing_mar_double_verifications.organization_id
    AND ia.facility_id=nursing_mar_double_verifications.facility_id
    AND ia.department_id IS NOT DISTINCT FROM nursing_mar_double_verifications.department_id
    AND ia.patient_id=nursing_mar_double_verifications.patient_id AND ia.status='admitted')
  AND EXISTS (SELECT 1 FROM pharmacy.prescriptions p
   JOIN pharmacy.prescription_items pi ON pi.prescription_id=p.id
   JOIN pharmacy.medications m ON m.id=pi.medication_id
   WHERE p.id=nursing_mar_double_verifications.prescription_id
    AND pi.id=nursing_mar_double_verifications.prescription_item_id
    AND m.id=nursing_mar_double_verifications.medication_id
    AND p.organization_id=nursing_mar_double_verifications.organization_id
    AND p.facility_id=nursing_mar_double_verifications.facility_id
    AND p.patient_id=nursing_mar_double_verifications.patient_id
    AND pi.organization_id=p.organization_id AND m.organization_id=p.organization_id
    AND p.status IN ('active','partially_dispensed')
    AND pi.status IN ('active','partially_dispensed') AND m.is_high_alert=true)
 );
ALTER TABLE hospital.nursing_medication_administrations
 ADD COLUMN IF NOT EXISTS double_verification_id uuid
 REFERENCES hospital.nursing_mar_double_verifications(id);
CREATE UNIQUE INDEX IF NOT EXISTS nursing_mar_double_verification_once_idx
 ON hospital.nursing_medication_administrations(double_verification_id)
 WHERE double_verification_id IS NOT NULL;
CREATE OR REPLACE FUNCTION hospital.enforce_mar_high_alert_double_verification()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,hospital,pharmacy,core AS $$
DECLARE v_high_alert boolean; v_verification hospital.nursing_mar_double_verifications%ROWTYPE;
BEGIN
 SELECT m.is_high_alert INTO v_high_alert FROM pharmacy.medications m
 WHERE m.id=NEW.medication_id AND m.organization_id=NEW.organization_id;
 IF COALESCE(v_high_alert,false) AND NEW.status='administered' THEN
  IF NEW.double_verification_id IS NULL THEN
   RAISE EXCEPTION 'Medicamento de alto risco: é obrigatória a dupla verificação por outro profissional.';
  END IF;
  SELECT * INTO v_verification FROM hospital.nursing_mar_double_verifications v
   WHERE v.id=NEW.double_verification_id FOR UPDATE;
  IF NOT FOUND OR v_verification.organization_id<>NEW.organization_id
   OR v_verification.facility_id<>NEW.facility_id
   OR v_verification.department_id IS DISTINCT FROM NEW.department_id
   OR v_verification.admission_id<>NEW.admission_id
   OR v_verification.patient_id<>NEW.patient_id
   OR v_verification.prescription_id<>NEW.prescription_id
   OR v_verification.prescription_item_id<>NEW.prescription_item_id
   OR v_verification.medication_id<>NEW.medication_id
   OR v_verification.verified_dose<>NEW.dose_administered
   OR v_verification.verified_route<>NEW.route
   OR v_verification.verifier_user_id=NEW.recorded_by
   OR v_verification.consumed_at IS NOT NULL THEN
   RAISE EXCEPTION 'Dupla verificação inválida, divergente, já utilizada ou feita pelo mesmo profissional.';
  END IF;
  UPDATE hospital.nursing_mar_double_verifications
   SET consumed_at=now(),consumed_by=NEW.recorded_by
   WHERE id=NEW.double_verification_id;
 ELSIF NEW.double_verification_id IS NOT NULL THEN
  RAISE EXCEPTION 'A confirmação de alto risco só pode ser associada a uma administração efectivamente registada.';
 END IF;
 RETURN NEW;
END; $$;
DROP TRIGGER IF EXISTS nursing_mar_high_alert_double_verification ON hospital.nursing_medication_administrations;
CREATE TRIGGER nursing_mar_high_alert_double_verification
 BEFORE INSERT ON hospital.nursing_medication_administrations
 FOR EACH ROW EXECUTE FUNCTION hospital.enforce_mar_high_alert_double_verification();
GRANT SELECT,INSERT ON hospital.nursing_mar_double_verifications TO authenticated;
