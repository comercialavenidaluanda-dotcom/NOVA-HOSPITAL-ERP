-- OT-008: remove one verified duplicate, non-unique patient-name index.
-- The remaining patient_records_org_name_idx has the identical definition.
-- Neither index backs a constraint; the table currently contains four records.
-- No table rows, constraints, grants, or policies are modified.
DROP INDEX IF EXISTS patient.patient_records_org_name_search_idx;
