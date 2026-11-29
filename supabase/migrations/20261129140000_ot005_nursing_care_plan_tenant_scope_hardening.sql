-- NOVA HOSPITAL ERP
-- OT-005: harden nursing care-plan tenant and admission correlation.
-- Safe, additive security migration: replaces only RLS policies; no data is changed.

DROP POLICY IF EXISTS nursing_care_events_insert ON hospital.nursing_care_events;
CREATE POLICY nursing_care_events_insert
ON hospital.nursing_care_events
FOR INSERT TO authenticated
WITH CHECK (
  performed_by = auth.uid()
  AND core.has_org_permission(organization_id, 'hospital.nursing.write')
  AND EXISTS (
    SELECT 1
    FROM hospital.nursing_care_plans p
    WHERE p.id = nursing_care_events.plan_id
      AND p.organization_id = nursing_care_events.organization_id
      AND p.admission_id = nursing_care_events.admission_id
      AND p.status = 'active'
      AND core.has_facility_department_access(p.organization_id, p.facility_id, p.department_id)
  )
  AND EXISTS (
    SELECT 1
    FROM hospital.nursing_care_plan_items i
    WHERE i.id = nursing_care_events.plan_item_id
      AND i.plan_id = nursing_care_events.plan_id
      AND i.organization_id = nursing_care_events.organization_id
      AND i.admission_id = nursing_care_events.admission_id
  )
);

DROP POLICY IF EXISTS nursing_care_events_read ON hospital.nursing_care_events;
CREATE POLICY nursing_care_events_read
ON hospital.nursing_care_events
FOR SELECT TO authenticated
USING (
  core.has_org_permission(organization_id, 'hospital.nursing.read')
  AND EXISTS (
    SELECT 1
    FROM hospital.nursing_care_plans p
    WHERE p.id = nursing_care_events.plan_id
      AND p.organization_id = nursing_care_events.organization_id
      AND p.admission_id = nursing_care_events.admission_id
      AND core.has_facility_department_access(p.organization_id, p.facility_id, p.department_id)
  )
  AND EXISTS (
    SELECT 1
    FROM hospital.nursing_care_plan_items i
    WHERE i.id = nursing_care_events.plan_item_id
      AND i.plan_id = nursing_care_events.plan_id
      AND i.organization_id = nursing_care_events.organization_id
      AND i.admission_id = nursing_care_events.admission_id
  )
);

DROP POLICY IF EXISTS nursing_care_items_insert ON hospital.nursing_care_plan_items;
CREATE POLICY nursing_care_items_insert
ON hospital.nursing_care_plan_items
FOR INSERT TO authenticated
WITH CHECK (
  created_by = auth.uid()
  AND core.has_org_permission(organization_id, 'hospital.nursing.write')
  AND EXISTS (
    SELECT 1
    FROM hospital.nursing_care_plans p
    WHERE p.id = nursing_care_plan_items.plan_id
      AND p.organization_id = nursing_care_plan_items.organization_id
      AND p.admission_id = nursing_care_plan_items.admission_id
      AND p.status IN ('draft','active')
      AND core.has_facility_department_access(p.organization_id, p.facility_id, p.department_id)
  )
);

DROP POLICY IF EXISTS nursing_care_items_update ON hospital.nursing_care_plan_items;
CREATE POLICY nursing_care_items_update
ON hospital.nursing_care_plan_items
FOR UPDATE TO authenticated
USING (
  core.has_org_permission(organization_id, 'hospital.nursing.write')
  AND EXISTS (
    SELECT 1
    FROM hospital.nursing_care_plans p
    WHERE p.id = nursing_care_plan_items.plan_id
      AND p.organization_id = nursing_care_plan_items.organization_id
      AND p.admission_id = nursing_care_plan_items.admission_id
      AND p.status IN ('draft','active')
      AND core.has_facility_department_access(p.organization_id, p.facility_id, p.department_id)
  )
)
WITH CHECK (
  core.has_org_permission(organization_id, 'hospital.nursing.write')
  AND EXISTS (
    SELECT 1
    FROM hospital.nursing_care_plans p
    WHERE p.id = nursing_care_plan_items.plan_id
      AND p.organization_id = nursing_care_plan_items.organization_id
      AND p.admission_id = nursing_care_plan_items.admission_id
      AND p.status IN ('draft','active')
      AND core.has_facility_department_access(p.organization_id, p.facility_id, p.department_id)
  )
);
