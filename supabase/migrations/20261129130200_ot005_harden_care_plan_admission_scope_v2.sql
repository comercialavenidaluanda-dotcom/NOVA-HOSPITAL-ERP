-- NOVA HOSPITAL ERP
-- OT-005 follow-up: enforce correlated admission and tenant scope for nursing plans.
-- Replaces permissive RLS expressions only; no clinical rows are modified.

DROP POLICY IF EXISTS nursing_care_items_read ON hospital.nursing_care_plan_items;
CREATE POLICY nursing_care_items_read
ON hospital.nursing_care_plan_items
FOR SELECT TO authenticated
USING (
  core.has_org_permission(organization_id, 'hospital.nursing.read')
  AND EXISTS (
    SELECT 1
    FROM hospital.nursing_care_plans p
    WHERE p.id = nursing_care_plan_items.plan_id
      AND p.organization_id = nursing_care_plan_items.organization_id
      AND p.admission_id = nursing_care_plan_items.admission_id
      AND core.has_facility_department_access(p.organization_id, p.facility_id, p.department_id)
  )
);

DROP POLICY IF EXISTS nursing_care_plans_insert ON hospital.nursing_care_plans;
CREATE POLICY nursing_care_plans_insert
ON hospital.nursing_care_plans
FOR INSERT TO authenticated
WITH CHECK (
  created_by = auth.uid()
  AND core.has_org_permission(organization_id, 'hospital.nursing.write')
  AND core.has_facility_department_access(organization_id, facility_id, department_id)
  AND EXISTS (
    SELECT 1
    FROM hospital.inpatient_admissions a
    WHERE a.id = nursing_care_plans.admission_id
      AND a.organization_id = nursing_care_plans.organization_id
      AND a.facility_id = nursing_care_plans.facility_id
      AND a.department_id = nursing_care_plans.department_id
      AND a.patient_id = nursing_care_plans.patient_id
      AND a.status = 'admitted'
  )
);
