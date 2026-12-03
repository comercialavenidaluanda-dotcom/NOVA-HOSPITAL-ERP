DROP POLICY IF EXISTS diagnostic_inventory_movements_insert ON clinical.diagnostic_inventory_movements;
CREATE POLICY diagnostic_inventory_movements_insert ON clinical.diagnostic_inventory_movements FOR INSERT TO authenticated
WITH CHECK(core.has_org_permission(organization_id,'diagnostics.catalog.manage') AND actor_user_id=(select auth.uid())
AND (core.has_org_permission(organization_id,'clinical.scope.override') OR core.has_facility_department_access(organization_id,facility_id,NULL)));
DROP POLICY IF EXISTS diagnostic_equipment_events_insert ON clinical.diagnostic_equipment_events;
CREATE POLICY diagnostic_equipment_events_insert ON clinical.diagnostic_equipment_events FOR INSERT TO authenticated
WITH CHECK(core.has_org_permission(organization_id,'diagnostics.catalog.manage') AND actor_user_id=(select auth.uid())
AND (core.has_org_permission(organization_id,'clinical.scope.override') OR core.has_facility_department_access(organization_id,facility_id,NULL)));
DROP POLICY IF EXISTS diagnostic_quality_control_insert ON clinical.diagnostic_quality_control_runs;
CREATE POLICY diagnostic_quality_control_insert ON clinical.diagnostic_quality_control_runs FOR INSERT TO authenticated
WITH CHECK(core.has_org_permission(organization_id,'diagnostics.catalog.manage') AND performed_by=(select auth.uid())
AND (core.has_org_permission(organization_id,'clinical.scope.override') OR core.has_facility_department_access(organization_id,facility_id,NULL)));
CREATE INDEX diagnostic_equipment_events_org_fk_idx ON clinical.diagnostic_equipment_events(organization_id);