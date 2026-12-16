-- Permission-scoped read access must allow each workflow actor to read
-- the rows their SECURITY INVOKER RPCs operate on, without granting cross-tenant access.
drop policy if exists procurement_requisitions_read on hospital.procurement_requisitions;
create policy procurement_requisitions_read on hospital.procurement_requisitions for select to authenticated
using (
 core.has_org_permission(organization_id,'procurement.read')
 or core.has_org_permission(organization_id,'procurement.requisition.manage')
 or core.has_org_permission(organization_id,'procurement.requisition.approve')
 or core.has_org_permission(organization_id,'procurement.quote.manage')
 or core.has_org_permission(organization_id,'procurement.order.manage')
 or (requester_user_id=auth.uid() and core.has_org_permission(organization_id,'procurement.requisition.create'))
);
drop policy if exists procurement_requisition_items_read on hospital.procurement_requisition_items;
create policy procurement_requisition_items_read on hospital.procurement_requisition_items for select to authenticated
using (
 core.has_org_permission(organization_id,'procurement.read')
 or core.has_org_permission(organization_id,'procurement.requisition.manage')
 or core.has_org_permission(organization_id,'procurement.requisition.approve')
 or core.has_org_permission(organization_id,'procurement.quote.manage')
 or core.has_org_permission(organization_id,'procurement.order.manage')
 or exists(
  select 1 from hospital.procurement_requisitions r
  where r.id=procurement_requisition_items.requisition_id
    and r.organization_id=procurement_requisition_items.organization_id
    and r.facility_id=procurement_requisition_items.facility_id
    and r.requester_user_id=auth.uid()
    and core.has_org_permission(r.organization_id,'procurement.requisition.create')
 )
);
drop policy if exists procurement_orders_read on hospital.procurement_orders;
create policy procurement_orders_read on hospital.procurement_orders for select to authenticated
using (
 core.has_org_permission(organization_id,'procurement.read')
 or core.has_org_permission(organization_id,'procurement.order.manage')
 or core.has_org_permission(organization_id,'procurement.order.approve')
 or core.has_org_permission(organization_id,'procurement.receipt.manage')
 or core.has_org_permission(organization_id,'maintenance.asset.manage')
);