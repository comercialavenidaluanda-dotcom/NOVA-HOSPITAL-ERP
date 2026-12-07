
alter table documents.document_templates enable row level security;
alter table documents.issued_documents enable row level security;
grant select on documents.document_templates,documents.issued_documents to authenticated;

drop policy if exists document_templates_read_issuers on documents.document_templates;
create policy document_templates_read_issuers on documents.document_templates
for select to authenticated
using (
 core.has_org_permission(organization_id,'documents.issue')
 or (
  nullif(template_config->>'required_permission','') is not null
  and core.has_org_permission(organization_id,template_config->>'required_permission')
 )
);

drop policy if exists issued_documents_read_scoped on documents.issued_documents;
create policy issued_documents_read_scoped on documents.issued_documents
for select to authenticated
using (
 core.has_org_permission(organization_id,'documents.read')
 or issued_by=(select auth.uid())
 or exists (
  select 1 from documents.document_templates t
  where t.id=issued_documents.template_id
   and nullif(t.template_config->>'required_permission','') is not null
   and core.has_org_permission(organization_id,t.template_config->>'required_permission')
 )
);

alter function public.api_get_reception_document_templates(uuid) security invoker;
alter function public.api_list_reception_issued_documents(uuid,timestamptz,timestamptz,integer) security invoker;
alter function public.api_get_available_document_templates(uuid) security invoker;
alter function public.api_list_accessible_issued_documents(uuid,timestamptz,timestamptz,integer) security invoker;
