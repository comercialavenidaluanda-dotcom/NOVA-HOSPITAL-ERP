-- OT-020 lifecycle RLS alignment: preserve invoker checks and permit authorised workflow transitions.
drop policy if exists procurement_events_insert on hospital.procurement_events;
create policy procurement_events_insert on hospital.procurement_events for insert to authenticated
with check (
 core.has_org_permission(organization_id,'procurement.requisition.manage')
 or core.has_org_permission(organization_id,'procurement.requisition.approve')
 or core.has_org_permission(organization_id,'procurement.quote.manage')
 or core.has_org_permission(organization_id,'procurement.order.manage')
 or core.has_org_permission(organization_id,'procurement.receipt.manage')
 or (entity_type='requisition' and core.has_org_permission(organization_id,'procurement.requisition.create'))
);
drop policy if exists procurement_requisitions_update on hospital.procurement_requisitions;
create policy procurement_requisitions_update on hospital.procurement_requisitions for update to authenticated
using (core.has_org_permission(organization_id,'procurement.requisition.manage') or core.has_org_permission(organization_id,'procurement.requisition.approve') or (requester_user_id=auth.uid() and status='draft' and core.has_org_permission(organization_id,'procurement.requisition.create')))
with check (core.has_org_permission(organization_id,'procurement.requisition.manage') or core.has_org_permission(organization_id,'procurement.requisition.approve') or (requester_user_id=auth.uid() and status in ('draft','submitted') and core.has_org_permission(organization_id,'procurement.requisition.create')));
drop policy if exists procurement_orders_update on hospital.procurement_orders;
create policy procurement_orders_update on hospital.procurement_orders for update to authenticated
using (core.has_org_permission(organization_id,'procurement.order.manage') or core.has_org_permission(organization_id,'procurement.order.approve') or core.has_org_permission(organization_id,'procurement.receipt.manage'))
with check (core.has_org_permission(organization_id,'procurement.order.manage') or core.has_org_permission(organization_id,'procurement.order.approve') or core.has_org_permission(organization_id,'procurement.receipt.manage'));