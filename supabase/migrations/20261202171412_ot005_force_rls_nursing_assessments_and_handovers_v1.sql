-- Reconciliation copy of the migration already applied to the production database.
-- Source of truth verified on 2026-12-02: hospital.nursing_assessments and
-- hospital.nursing_handovers already had RLS enabled; this migration forces it.
ALTER TABLE hospital.nursing_assessments FORCE ROW LEVEL SECURITY;
ALTER TABLE hospital.nursing_handovers FORCE ROW LEVEL SECURITY;
