
create or replace function public.api_get_reception_document_templates(p_organization_id uuid)
returns table(document_code text,display_name text,category text,template_config jsonb,paper_size text,orientation text)
language plpgsql security definer set search_path=''
as $$
begin
 if auth.uid() is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000'; end if;
 if not (core.has_org_permission(p_organization_id,'reception.queue.manage') or core.has_org_permission(p_organization_id,'documents.issue')) then raise exception 'PERMISSION_DENIED' using errcode='42501'; end if;
 return query select t.document_code,t.display_name,t.category,t.template_config,t.paper_size,t.orientation
 from documents.document_templates t
 where t.organization_id=p_organization_id and t.enabled and coalesce((t.template_config->>'reception_enabled')::boolean,false)
 order by t.display_name;
end; $$;

create or replace function public.api_list_reception_issued_documents(
 p_organization_id uuid,p_from timestamptz default null,p_to timestamptz default null,p_limit integer default 50
) returns table(id uuid,document_code text,document_number text,document_status text,patient_id uuid,related_resource_type text,related_resource_id uuid,content_snapshot jsonb,issued_by uuid,issued_at timestamptz)
language plpgsql security definer set search_path=''
as $$
begin
 if auth.uid() is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000'; end if;
 if not (core.has_org_permission(p_organization_id,'reception.queue.manage') or core.has_org_permission(p_organization_id,'documents.issue')) then raise exception 'PERMISSION_DENIED' using errcode='42501'; end if;
 return query select d.id,d.document_code,d.document_number,d.document_status,d.patient_id,d.related_resource_type,d.related_resource_id,d.content_snapshot,d.issued_by,d.issued_at
 from documents.issued_documents d join documents.document_templates t on t.id=d.template_id
 where d.organization_id=p_organization_id and d.issued_at>=coalesce(p_from,now()-interval '30 days') and d.issued_at<=coalesce(p_to,now()+interval '1 day')
 and coalesce((t.template_config->>'reception_enabled')::boolean,false)
 order by d.issued_at desc limit greatest(1,least(coalesce(p_limit,50),200));
end; $$;

create or replace function public.api_get_available_document_templates(p_organization_id uuid)
returns table(document_code text,display_name text,category text,template_config jsonb,paper_size text,orientation text)
language plpgsql security definer set search_path=''
as $$
begin
 if auth.uid() is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000'; end if;
 if not core.is_org_member(p_organization_id) then raise exception 'ORGANIZATION_ACCESS_DENIED' using errcode='42501'; end if;
 return query select t.document_code,t.display_name,t.category,t.template_config,t.paper_size,t.orientation
 from documents.document_templates t
 where t.organization_id=p_organization_id and t.enabled and (
  core.has_org_permission(p_organization_id,'documents.issue') or
  (nullif(t.template_config->>'required_permission','') is not null and core.has_org_permission(p_organization_id,t.template_config->>'required_permission'))
 )
 order by t.category,t.display_name;
end; $$;

create or replace function public.api_list_accessible_issued_documents(
 p_organization_id uuid,p_from timestamptz default null,p_to timestamptz default null,p_limit integer default 100
) returns table(id uuid,document_code text,document_number text,document_status text,patient_id uuid,content_snapshot jsonb,issued_by uuid,issued_at timestamptz)
language plpgsql security definer set search_path=''
as $$
begin
 if auth.uid() is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000'; end if;
 if not core.is_org_member(p_organization_id) then raise exception 'ORGANIZATION_ACCESS_DENIED' using errcode='42501'; end if;
 return query select d.id,d.document_code,d.document_number,d.document_status,d.patient_id,d.content_snapshot,d.issued_by,d.issued_at
 from documents.issued_documents d join documents.document_templates t on t.id=d.template_id
 where d.organization_id=p_organization_id and d.issued_at>=coalesce(p_from,now()-interval '30 days') and d.issued_at<=coalesce(p_to,now()+interval '1 day')
 and (core.has_org_permission(p_organization_id,'documents.read') or d.issued_by=auth.uid() or
  (nullif(t.template_config->>'required_permission','') is not null and core.has_org_permission(p_organization_id,t.template_config->>'required_permission')))
 order by d.issued_at desc limit greatest(1,least(coalesce(p_limit,100),500));
end; $$;

revoke all on function public.api_get_reception_document_templates(uuid) from public,anon;
revoke all on function public.api_list_reception_issued_documents(uuid,timestamptz,timestamptz,integer) from public,anon;
revoke all on function public.api_get_available_document_templates(uuid) from public,anon;
revoke all on function public.api_list_accessible_issued_documents(uuid,timestamptz,timestamptz,integer) from public,anon;
grant execute on function public.api_get_reception_document_templates(uuid) to authenticated;
grant execute on function public.api_list_reception_issued_documents(uuid,timestamptz,timestamptz,integer) to authenticated;
grant execute on function public.api_get_available_document_templates(uuid) to authenticated;
grant execute on function public.api_list_accessible_issued_documents(uuid,timestamptz,timestamptz,integer) to authenticated;
