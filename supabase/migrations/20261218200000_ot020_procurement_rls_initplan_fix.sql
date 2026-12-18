-- Performance hardening for live Procurement RLS policies.
-- Preserve authorization semantics while evaluating auth.uid() once per statement.
drop policy if exists procurement_requisition_items_insert on hospital.procurement_requisition_items;
create policy procurement_requisition_items_insert
on hospital.procurement_requisition_items
for insert to authenticated
with check (
 core.has_org_permission(organization_id,'procurement.requisition.manage')
 or exists (
  select 1 from hospital.procurement_requisitions r
  where r.id=procurement_requisition_items.requisition_id
    and r.organization_id=procurement_requisition_items.organization_id
    and r.facility_id=procurement_requisition_items.facility_id
    and r.requester_user_id=(select auth.uid())
    and r.status in ('draft','submitted')
    and core.has_org_permission(r.organization_id,'procurement.requisition.create')
 )
);

drop policy if exists procurement_requisition_items_read on hospital.procurement_requisition_items;
create policy procurement_requisition_items_read
on hospital.procurement_requisition_items
for select to authenticated
using (
 core.has_org_permission(organization_id,'procurement.read')
 or core.has_org_permission(organization_id,'procurement.requisition.manage')
 or core.has_org_permission(organization_id,'procurement.requisition.approve')
 or core.has_org_permission(organization_id,'procurement.quote.manage')
 or core.has_org_permission(organization_id,'procurement.order.manage')
 or exists (
  select 1 from hospital.procurement_requisitions r
  where r.id=procurement_requisition_items.requisition_id
    and r.organization_id=procurement_requisition_items.organization_id
    and r.facility_id=procurement_requisition_items.facility_id
    and r.requester_user_id=(select auth.uid())
    and core.has_org_permission(r.organization_id,'procurement.requisition.create')
 )
);

drop policy if exists procurement_requisitions_insert on hospital.procurement_requisitions;
create policy procurement_requisitions_insert
on hospital.procurement_requisitions
for insert to authenticated
with check (
 requester_user_id=(select auth.uid())
 and core.has_org_permission(organization_id,'procurement.requisition.create')
 and core.has_facility_department_access(organization_id,facility_id,department_id)
);

drop policy if exists procurement_requisitions_read on hospital.procurement_requisitions;
create policy procurement_requisitions_read
on hospital.procurement_requisitions
for select to authenticated
using (
 core.has_org_permission(organization_id,'procurement.read')
 or core.has_org_permission(organization_id,'procurement.requisition.manage')
 or core.has_org_permission(organization_id,'procurement.requisition.approve')
 or core.has_org_permission(organization_id,'procurement.quote.manage')
 or core.has_org_permission(organization_id,'procurement.order.manage')
 or (
  requester_user_id=(select auth.uid())
  and core.has_org_permission(organization_id,'procurement.requisition.create')
 )
);

drop policy if exists procurement_requisitions_update on hospital.procurement_requisitions;
create policy procurement_requisitions_update
on hospital.procurement_requisitions
for update to authenticated
using (
 core.has_org_permission(organization_id,'procurement.requisition.manage')
 or core.has_org_permission(organization_id,'procurement.requisition.approve')
 or (
  requester_user_id=(select auth.uid())
  and status='draft'
  and core.has_org_permission(organization_id,'procurement.requisition.create')
 )
)
with check (
 core.has_org_permission(organization_id,'procurement.requisition.manage')
 or core.has_org_permission(organization_id,'procurement.requisition.approve')
 or (
  requester_user_id=(select auth.uid())
  and status in ('draft','submitted')
  and core.has_org_permission(organization_id,'procurement.requisition.create')
 )
);
