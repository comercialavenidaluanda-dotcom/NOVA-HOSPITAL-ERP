create table if not exists hospital.inpatient_transfer_document_receipts (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null references core.organizations(id),
 facility_id uuid not null references core.facilities(id),
 department_id uuid not null references core.departments(id),
 admission_id uuid not null references hospital.inpatient_admissions(id),
 movement_id uuid not null references hospital.inpatient_bed_movements(id),
 queue_id uuid not null unique references hospital.inpatient_transfer_document_queue(id),
 issued_document_id uuid not null references documents.issued_documents(id),
 receipt_status text not null default 'received' check (receipt_status in ('received')),
 received_by uuid not null references auth.users(id),
 received_at timestamptz not null default now(),
 notes text check (notes is null or length(notes)<=1000),
 created_at timestamptz not null default now()
);
create index if not exists inpatient_transfer_receipts_scope_time_idx on hospital.inpatient_transfer_document_receipts (organization_id,admission_id,received_at desc);
alter table hospital.inpatient_transfer_document_receipts enable row level security;
alter table hospital.inpatient_transfer_document_receipts force row level security;
drop policy if exists inpatient_transfer_receipts_read_scoped on hospital.inpatient_transfer_document_receipts;
create policy inpatient_transfer_receipts_read_scoped on hospital.inpatient_transfer_document_receipts for select to authenticated
using (core.has_org_permission(organization_id,'hospital.inpatient.transfer') and core.has_facility_department_access(organization_id,facility_id,department_id));
drop policy if exists inpatient_transfer_receipts_insert_scoped on hospital.inpatient_transfer_document_receipts;
create policy inpatient_transfer_receipts_insert_scoped on hospital.inpatient_transfer_document_receipts for insert to authenticated
with check (
 received_by=auth.uid() and core.has_org_permission(organization_id,'hospital.inpatient.transfer')
 and core.has_facility_department_access(organization_id,facility_id,department_id)
 and exists (select 1 from hospital.inpatient_transfer_document_queue q
  where q.id=inpatient_transfer_document_receipts.queue_id
   and q.organization_id=inpatient_transfer_document_receipts.organization_id
   and q.facility_id=inpatient_transfer_document_receipts.facility_id
   and q.department_id=inpatient_transfer_document_receipts.department_id
   and q.admission_id=inpatient_transfer_document_receipts.admission_id
   and q.movement_id=inpatient_transfer_document_receipts.movement_id
   and q.issued_document_id=inpatient_transfer_document_receipts.issued_document_id and q.status='issued')
);
revoke all on table hospital.inpatient_transfer_document_receipts from anon,authenticated;
grant select,insert on table hospital.inpatient_transfer_document_receipts to authenticated;
revoke update,delete on table hospital.inpatient_transfer_document_receipts from anon,authenticated;