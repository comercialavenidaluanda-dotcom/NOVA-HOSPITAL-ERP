-- OT-020 hardening: scope requisition item visibility and writes to requester/approver.
BEGIN;
DROP POLICY IF EXISTS procurement_requisition_items_read ON hospital.procurement_requisition_items;
CREATE POLICY procurement_requisition_items_read ON hospital.procurement_requisition_items FOR SELECT TO authenticated
USING (
 core.has_org_permission(organization_id,'procurement.read')
 OR core.has_org_permission(organization_id,'procurement.requisition.manage')
 OR EXISTS (
  SELECT 1 FROM hospital.procurement_requisitions r
  WHERE r.id=procurement_requisition_items.requisition_id
    AND r.organization_id=procurement_requisition_items.organization_id
    AND r.facility_id=procurement_requisition_items.facility_id
    AND r.requester_user_id=auth.uid()
    AND core.has_org_permission(r.organization_id,'procurement.requisition.create')
 )
);
DROP POLICY IF EXISTS procurement_requisition_items_manage ON hospital.procurement_requisition_items;
CREATE POLICY procurement_requisition_items_insert ON hospital.procurement_requisition_items FOR INSERT TO authenticated
WITH CHECK (
 core.has_org_permission(organization_id,'procurement.requisition.manage')
 OR EXISTS (
  SELECT 1 FROM hospital.procurement_requisitions r
  WHERE r.id=procurement_requisition_items.requisition_id
    AND r.organization_id=procurement_requisition_items.organization_id
    AND r.facility_id=procurement_requisition_items.facility_id
    AND r.requester_user_id=auth.uid()
    AND r.status IN ('draft','submitted')
    AND core.has_org_permission(r.organization_id,'procurement.requisition.create')
 )
);
REVOKE UPDATE,DELETE ON hospital.procurement_requisition_items FROM authenticated;
GRANT SELECT,INSERT ON hospital.procurement_requisition_items TO authenticated;
COMMIT;