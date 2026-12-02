-- Reconciliation copy of the migration already applied to the database.
-- RLS was already enabled on both tables; this forces row-level security for table owners.
ALTER TABLE hospital.nursing_assessments FORCE ROW LEVEL SECURITY;
ALTER TABLE hospital.nursing_handovers FORCE ROW LEVEL SECURITY;
