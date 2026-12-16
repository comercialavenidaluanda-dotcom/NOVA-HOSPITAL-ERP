-- Permit receipt and asset managers to inspect and update received order lines.
drop policy if exists procurement_order_items_read on hospital.procurement_order_items;
create policy procurement_order_items_read on hospital.procurement_order_items for select to authenticated
using (core.has_org_permission(organization_id,'procurement.read')
 or core.has_org_permission(organization_id,'procurement.order.manage')
 or core.has_org_permission(organization_id,'procurement.receipt.manage')
 or core.has_org_permission(organization_id,'maintenance.asset.manage'));
drop policy if exists procurement_order_items_receipt_asset_update on hospital.procurement_order_items;
create policy procurement_order_items_receipt_asset_update on hospital.procurement_order_items for update to authenticated
using (core.has_org_permission(organization_id,'procurement.receipt.manage') or core.has_org_permission(organization_id,'maintenance.asset.manage'))
with check (core.has_org_permission(organization_id,'procurement.receipt.manage') or core.has_org_permission(organization_id,'maintenance.asset.manage'));