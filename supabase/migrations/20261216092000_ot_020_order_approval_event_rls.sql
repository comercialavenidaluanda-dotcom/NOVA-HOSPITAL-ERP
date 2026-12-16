-- Allow order approvers to append the order approval audit event.
drop policy if exists procurement_events_insert on hospital.procurement_events;
create policy procurement_events_insert on hospital.procurement_events for insert to authenticated
with check (
 core.has_org_permission(organization_id,'procurement.requisition.manage')
 or core.has_org_permission(organization_id,'procurement.requisition.approve')
 or core.has_org_permission(organization_id,'procurement.quote.manage')
 or core.has_org_permission(organization_id,'procurement.order.manage')
 or core.has_org_permission(organization_id,'procurement.order.approve')
 or core.has_org_permission(organization_id,'procurement.receipt.manage')
 or (entity_type='requisition' and core.has_org_permission(organization_id,'procurement.requisition.create'))
);