
create policy patient_module_links_backend_access
on patient.module_links
for all to service_role
using (true)
with check (true);

create index if not exists patient_records_created_by_idx
on patient.records (created_by);
