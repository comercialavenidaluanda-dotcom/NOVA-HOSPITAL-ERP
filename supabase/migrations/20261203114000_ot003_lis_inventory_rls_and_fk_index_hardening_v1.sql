-- Tighten inventory/equipment policies to avoid duplicate permissive SELECT policies.
DROP POLICY IF EXISTS diagnostic_inventory_items_manage ON clinical.diagnostic_inventory_items;
CREATE POLICY diagnostic_inventory_items_insert ON clinical.diagnostic_inventory_items FOR INSERT TO authenticated
 WITH CHECK(core.has_org_permission(organization_id,'diagnostics.catalog.manage') AND (core.has_org_permission(organization_id,'clinical.scope.override') OR core.has_facility_department_access(organization_id,facility_id,department_id)));
CREATE POLICY diagnostic_inventory_items_update ON clinical.diagnostic_inventory_items FOR UPDATE TO authenticated
 USING(core.has_org_permission(organization_id,'diagnostics.catalog.manage') AND (core.has_org_permission(organization_id,'clinical.scope.override') OR core.has_facility_department_access(organization_id,facility_id,department_id)))
 WITH CHECK(core.has_org_permission(organization_id,'diagnostics.catalog.manage') AND (core.has_org_permission(organization_id,'clinical.scope.override') OR core.has_facility_department_access(organization_id,facility_id,department_id)));
DROP POLICY IF EXISTS diagnostic_equipment_manage ON clinical.diagnostic_equipment;
CREATE POLICY diagnostic_equipment_insert ON clinical.diagnostic_equipment FOR INSERT TO authenticated
 WITH CHECK(core.has_org_permission(organization_id,'diagnostics.catalog.manage') AND (core.has_org_permission(organization_id,'clinical.scope.override') OR core.has_facility_department_access(organization_id,facility_id,department_id)));
CREATE POLICY diagnostic_equipment_update ON clinical.diagnostic_equipment FOR UPDATE TO authenticated
 USING(core.has_org_permission(organization_id,'diagnostics.catalog.manage') AND (core.has_org_permission(organization_id,'clinical.scope.override') OR core.has_facility_department_access(organization_id,facility_id,department_id)))
 WITH CHECK(core.has_org_permission(organization_id,'diagnostics.catalog.manage') AND (core.has_org_permission(organization_id,'clinical.scope.override') OR core.has_facility_department_access(organization_id,facility_id,department_id)));
CREATE INDEX diagnostic_inventory_items_facility_fk_idx ON clinical.diagnostic_inventory_items(facility_id);
CREATE INDEX diagnostic_inventory_items_department_fk_idx ON clinical.diagnostic_inventory_items(department_id);
CREATE INDEX diagnostic_inventory_items_creator_fk_idx ON clinical.diagnostic_inventory_items(created_by);
CREATE INDEX diagnostic_inventory_lots_facility_fk_idx ON clinical.diagnostic_inventory_lots(facility_id);
CREATE INDEX diagnostic_inventory_lots_item_org_facility_fk_idx ON clinical.diagnostic_inventory_lots(item_id,organization_id,facility_id);
CREATE INDEX diagnostic_inventory_lots_creator_fk_idx ON clinical.diagnostic_inventory_lots(created_by);
CREATE INDEX diagnostic_inventory_movements_facility_fk_idx ON clinical.diagnostic_inventory_movements(facility_id);
CREATE INDEX diagnostic_inventory_movements_item_org_facility_fk_idx ON clinical.diagnostic_inventory_movements(item_id,organization_id,facility_id);
CREATE INDEX diagnostic_inventory_movements_lot_org_facility_fk_idx ON clinical.diagnostic_inventory_movements(lot_id,organization_id,facility_id);
CREATE INDEX diagnostic_inventory_movements_actor_fk_idx ON clinical.diagnostic_inventory_movements(actor_user_id);
CREATE INDEX diagnostic_equipment_facility_fk_idx ON clinical.diagnostic_equipment(facility_id);
CREATE INDEX diagnostic_equipment_department_fk_idx ON clinical.diagnostic_equipment(department_id);
CREATE INDEX diagnostic_equipment_creator_fk_idx ON clinical.diagnostic_equipment(created_by);
CREATE INDEX diagnostic_equipment_events_facility_fk_idx ON clinical.diagnostic_equipment_events(facility_id);
CREATE INDEX diagnostic_equipment_events_equipment_fk_idx ON clinical.diagnostic_equipment_events(equipment_id,organization_id,facility_id);
CREATE INDEX diagnostic_equipment_events_actor_fk_idx ON clinical.diagnostic_equipment_events(actor_user_id);
CREATE INDEX diagnostic_quality_control_facility_fk_idx ON clinical.diagnostic_quality_control_runs(facility_id);
CREATE INDEX diagnostic_quality_control_equipment_fk_idx ON clinical.diagnostic_quality_control_runs(equipment_id,organization_id,facility_id);
CREATE INDEX diagnostic_quality_control_item_fk_idx ON clinical.diagnostic_quality_control_runs(inventory_item_id,organization_id,facility_id);
CREATE INDEX diagnostic_quality_control_operator_fk_idx ON clinical.diagnostic_quality_control_runs(performed_by);