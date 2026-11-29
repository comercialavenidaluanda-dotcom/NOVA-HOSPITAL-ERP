-- OT-005 | Verification freshness window: a second-person confirmation expires after 15 minutes.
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
   OR v_verification.verified_at>now()
   OR v_verification.verified_at<now()-interval '15 minutes'
   OR v_verification.consumed_at IS NOT NULL THEN
   RAISE EXCEPTION 'Dupla verificação inválida, divergente, expirada, já utilizada ou feita pelo mesmo profissional.';
  END IF;
  UPDATE hospital.nursing_mar_double_verifications
   SET consumed_at=now(),consumed_by=NEW.recorded_by
   WHERE id=NEW.double_verification_id;
 ELSIF NEW.double_verification_id IS NOT NULL THEN
  RAISE EXCEPTION 'A confirmação de alto risco só pode ser associada a uma administração efectivamente registada.';
 END IF;
 RETURN NEW;
END; $$;
