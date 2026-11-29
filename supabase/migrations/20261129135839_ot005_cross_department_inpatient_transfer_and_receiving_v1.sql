-- OT-005: cross-department and cross-facility inpatient transfers with receiving acknowledgement.
-- Additive and reversible in scope: existing movement rows remain intact.

ALTER TABLE hospital.inpatient_bed_movements
  ADD COLUMN IF NOT EXISTS from_facility_id uuid,
  ADD COLUMN IF NOT EXISTS from_department_id uuid,
  ADD COLUMN IF NOT EXISTS to_facility_id uuid,
  ADD COLUMN IF NOT EXISTS to_department_id uuid,
  ADD COLUMN IF NOT EXISTS receiving_status text NOT NULL DEFAULT 'accepted',
  ADD COLUMN IF NOT EXISTS received_by uuid,
  ADD COLUMN IF NOT EXISTS received_at timestamptz,
  ADD COLUMN IF NOT EXISTS receiving_notes text;

UPDATE hospital.inpatient_bed_movements
SET from_facility_id = COALESCE(from_facility_id, facility_id),
    from_department_id = COALESCE(from_department_id, department_id),
    to_facility_id = COALESCE(to_facility_id, facility_id),
    to_department_id = COALESCE(to_department_id, department_id)
WHERE from_facility_id IS NULL OR from_department_id IS NULL
   OR to_facility_id IS NULL OR to_department_id IS NULL;

ALTER TABLE hospital.inpatient_bed_movements
  DROP CONSTRAINT IF EXISTS inpatient_bed_movements_receiving_status_check;
ALTER TABLE hospital.inpatient_bed_movements
  ADD CONSTRAINT inpatient_bed_movements_receiving_status_check
  CHECK (receiving_status IN ('pending','accepted'));

CREATE INDEX IF NOT EXISTS inpatient_bed_movements_receiving_idx
  ON hospital.inpatient_bed_movements (organization_id, to_facility_id, to_department_id, receiving_status, moved_at DESC);

DROP POLICY IF EXISTS inpatient_movements_read_destination ON hospital.inpatient_bed_movements;
CREATE POLICY inpatient_movements_read_destination
ON hospital.inpatient_bed_movements
FOR SELECT TO authenticated
USING (
  receiving_status = 'pending'
  AND core.has_org_permission(organization_id, 'hospital.inpatient.read')
  AND core.has_facility_department_access(organization_id, to_facility_id, to_department_id)
);

CREATE OR REPLACE FUNCTION hospital.transfer_inpatient(
  p_organization_id uuid,
  p_admission_id uuid,
  p_to_bed_id uuid,
  p_reason text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_admission hospital.inpatient_admissions%rowtype;
  v_to_bed hospital.beds%rowtype;
  v_movement_id uuid;
BEGIN
  IF v_user_id IS NULL THEN RAISE EXCEPTION 'Autenticação obrigatória.'; END IF;
  IF p_reason IS NULL OR length(btrim(p_reason)) < 3 OR length(p_reason) > 1000 THEN
    RAISE EXCEPTION 'O motivo deve conter entre 3 e 1000 caracteres.';
  END IF;

  SELECT * INTO v_admission
  FROM hospital.inpatient_admissions
  WHERE id = p_admission_id AND organization_id = p_organization_id
  FOR UPDATE;

  IF NOT FOUND OR v_admission.status <> 'admitted' THEN
    RAISE EXCEPTION 'Internamento activo não encontrado.';
  END IF;

  IF NOT core.has_org_permission(p_organization_id, 'hospital.inpatient.transfer')
     OR NOT core.has_facility_department_access(p_organization_id, v_admission.facility_id, v_admission.department_id) THEN
    RAISE EXCEPTION 'Sem permissão para iniciar a transferência no serviço de origem.';
  END IF;

  SELECT b.* INTO v_to_bed
  FROM hospital.beds b
  JOIN hospital.wards w
    ON w.id = b.ward_id AND w.organization_id = b.organization_id
   AND w.facility_id = b.facility_id AND w.department_id = b.department_id
  JOIN hospital.rooms r
    ON r.id = b.room_id AND r.organization_id = b.organization_id
   AND r.facility_id = b.facility_id AND r.department_id = b.department_id
   AND r.ward_id = b.ward_id
  WHERE b.id = p_to_bed_id
    AND b.organization_id = p_organization_id
    AND b.is_active
    AND b.status = 'available'
    AND w.status = 'active'
    AND r.status = 'active'
  FOR UPDATE OF b;

  IF NOT FOUND THEN RAISE EXCEPTION 'A cama de destino não está disponível ou não pertence a uma estrutura activa.'; END IF;
  IF v_to_bed.id = v_admission.current_bed_id THEN RAISE EXCEPTION 'A cama de destino é a cama actual.'; END IF;

  IF NOT core.has_facility_department_access(p_organization_id, v_to_bed.facility_id, v_to_bed.department_id) THEN
    RAISE EXCEPTION 'Não possui acesso ao serviço de destino.';
  END IF;

  PERFORM set_config('hospital.internal_bed_state_change', 'on', true);

  UPDATE hospital.beds
  SET status = 'cleaning', updated_at = now()
  WHERE id = v_admission.current_bed_id
    AND organization_id = p_organization_id
    AND status = 'occupied';

  IF NOT FOUND THEN RAISE EXCEPTION 'O estado da cama de origem é inconsistente.'; END IF;

  UPDATE hospital.beds
  SET status = 'occupied', updated_at = now()
  WHERE id = v_to_bed.id AND organization_id = p_organization_id;

  UPDATE hospital.inpatient_admissions
  SET facility_id = v_to_bed.facility_id,
      department_id = v_to_bed.department_id,
      current_bed_id = v_to_bed.id,
      current_ward_id = v_to_bed.ward_id,
      updated_at = now()
  WHERE id = p_admission_id AND organization_id = p_organization_id;

  INSERT INTO hospital.inpatient_bed_movements (
    organization_id, facility_id, department_id, admission_id,
    from_bed_id, from_ward_id, to_bed_id, to_ward_id,
    movement_type, reason, moved_by,
    from_facility_id, from_department_id, to_facility_id, to_department_id,
    receiving_status
  )
  VALUES (
    p_organization_id, v_admission.facility_id, v_admission.department_id, p_admission_id,
    v_admission.current_bed_id, v_admission.current_ward_id, v_to_bed.id, v_to_bed.ward_id,
    'transfer', btrim(p_reason), v_user_id,
    v_admission.facility_id, v_admission.department_id, v_to_bed.facility_id, v_to_bed.department_id,
    'pending'
  )
  RETURNING id INTO v_movement_id;

  INSERT INTO hospital.inpatient_events (
    organization_id, facility_id, department_id, admission_id,
    event_type, event_data, actor_user_id
  )
  VALUES (
    p_organization_id, v_admission.facility_id, v_admission.department_id, p_admission_id,
    'transferred',
    jsonb_build_object(
      'from_bed_id', v_admission.current_bed_id,
      'to_bed_id', v_to_bed.id,
      'from_facility_id', v_admission.facility_id,
      'from_department_id', v_admission.department_id,
      'to_facility_id', v_to_bed.facility_id,
      'to_department_id', v_to_bed.department_id,
      'receiving_status', 'pending',
      'reason', btrim(p_reason)
    ),
    v_user_id
  );

  RETURN v_movement_id;
END;
$function$;

CREATE OR REPLACE FUNCTION hospital.receive_inpatient_transfer(
  p_organization_id uuid,
  p_movement_id uuid,
  p_notes text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_movement hospital.inpatient_bed_movements%rowtype;
BEGIN
  IF v_user_id IS NULL THEN RAISE EXCEPTION 'Autenticação obrigatória.'; END IF;
  IF p_notes IS NOT NULL AND length(p_notes) > 1000 THEN RAISE EXCEPTION 'Observações demasiado longas.'; END IF;

  SELECT * INTO v_movement
  FROM hospital.inpatient_bed_movements
  WHERE id = p_movement_id
    AND organization_id = p_organization_id
    AND movement_type = 'transfer'
  FOR UPDATE;

  IF NOT FOUND THEN RAISE EXCEPTION 'Transferência não encontrada.'; END IF;
  IF v_movement.receiving_status <> 'pending' THEN RAISE EXCEPTION 'Esta transferência já foi recebida.'; END IF;
  IF NOT core.has_org_permission(p_organization_id, 'hospital.inpatient.transfer')
     OR NOT core.has_facility_department_access(p_organization_id, v_movement.to_facility_id, v_movement.to_department_id) THEN
    RAISE EXCEPTION 'Sem permissão para confirmar a recepção no serviço de destino.';
  END IF;

  UPDATE hospital.inpatient_bed_movements
  SET receiving_status = 'accepted',
      received_by = v_user_id,
      received_at = now(),
      receiving_notes = NULLIF(btrim(p_notes), '')
  WHERE id = p_movement_id AND organization_id = p_organization_id;

  INSERT INTO hospital.inpatient_events (
    organization_id, facility_id, department_id, admission_id,
    event_type, event_data, actor_user_id
  )
  VALUES (
    p_organization_id, v_movement.to_facility_id, v_movement.to_department_id, v_movement.admission_id,
    'transfer_received',
    jsonb_build_object('movement_id', p_movement_id, 'received_at', now(), 'notes', NULLIF(btrim(p_notes), '')),
    v_user_id
  );

  RETURN p_movement_id;
END;
$function$;

REVOKE ALL ON FUNCTION hospital.transfer_inpatient(uuid,uuid,uuid,text) FROM PUBLIC;
REVOKE ALL ON FUNCTION hospital.transfer_inpatient(uuid,uuid,uuid,text) FROM anon;
GRANT EXECUTE ON FUNCTION hospital.transfer_inpatient(uuid,uuid,uuid,text) TO authenticated;

REVOKE ALL ON FUNCTION hospital.receive_inpatient_transfer(uuid,uuid,text) FROM PUBLIC;
REVOKE ALL ON FUNCTION hospital.receive_inpatient_transfer(uuid,uuid,text) FROM anon;
GRANT EXECUTE ON FUNCTION hospital.receive_inpatient_transfer(uuid,uuid,text) TO authenticated;
