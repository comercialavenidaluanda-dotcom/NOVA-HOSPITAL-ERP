-- OT-005: nursing clinical integrity and fluid-balance summary
-- Additive and reversible: no existing rows or workflows are deleted.

ALTER TABLE hospital.nursing_assessments
  ADD CONSTRAINT nursing_assessment_bp_order
  CHECK (
    systolic_bp IS NULL
    OR diastolic_bp IS NULL
    OR systolic_bp > diastolic_bp
  );

CREATE OR REPLACE FUNCTION hospital.get_nursing_fluid_balance_summary(
  p_organization_id uuid,
  p_admission_id uuid,
  p_period_start timestamptz DEFAULT (now() - interval '24 hours'),
  p_period_end timestamptz DEFAULT now()
)
RETURNS TABLE (
  intake_ml numeric,
  output_ml numeric,
  net_balance_ml numeric,
  entries_count bigint,
  period_start timestamptz,
  period_end timestamptz
)
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $function$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Autenticação obrigatória.';
  END IF;

  IF p_organization_id IS NULL OR p_admission_id IS NULL
     OR p_period_start IS NULL OR p_period_end IS NULL
     OR p_period_start >= p_period_end
     OR p_period_end - p_period_start > interval '31 days' THEN
    RAISE EXCEPTION 'Parâmetros ou intervalo de balanço hídrico inválidos.';
  END IF;

  RETURN QUERY
  SELECT
    COALESCE(sum(e.amount_ml) FILTER (WHERE e.entry_type = 'intake'), 0)::numeric,
    COALESCE(sum(e.amount_ml) FILTER (WHERE e.entry_type = 'output'), 0)::numeric,
    (
      COALESCE(sum(e.amount_ml) FILTER (WHERE e.entry_type = 'intake'), 0)
      - COALESCE(sum(e.amount_ml) FILTER (WHERE e.entry_type = 'output'), 0)
    )::numeric,
    count(*)::bigint,
    p_period_start,
    p_period_end
  FROM hospital.nursing_fluid_balance_entries AS e
  WHERE e.organization_id = p_organization_id
    AND e.admission_id = p_admission_id
    AND e.occurred_at >= p_period_start
    AND e.occurred_at < p_period_end;
END;
$function$;

REVOKE ALL ON FUNCTION hospital.get_nursing_fluid_balance_summary(uuid, uuid, timestamptz, timestamptz) FROM PUBLIC;
REVOKE ALL ON FUNCTION hospital.get_nursing_fluid_balance_summary(uuid, uuid, timestamptz, timestamptz) FROM anon;
GRANT EXECUTE ON FUNCTION hospital.get_nursing_fluid_balance_summary(uuid, uuid, timestamptz, timestamptz) TO authenticated;
