
create or replace function documents.issue_document_internal(
 p_organization_id uuid,
 p_document_code text,
 p_patient_id uuid,
 p_related_resource_type text,
 p_related_resource_id uuid,
 p_content jsonb
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
 v_template documents.document_templates%rowtype;
 v_series documents.fiscal_series%rowtype;
 v_settings documents.organization_document_settings%rowtype;
 v_sequence bigint;
 v_year integer;
 v_number text;
 v_series_id uuid;
 v_series_code text;
 v_snapshot jsonb;
 v_id uuid;
 v_agt_status text := 'not_applicable';
begin
 if auth.uid() is null then
  raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000';
 end if;
 if p_organization_id is null or not core.has_org_permission(p_organization_id,'documents.issue') then
  raise exception 'PERMISSION_DENIED' using errcode='42501';
 end if;
 if coalesce(length(trim(p_document_code)),0)<2 or jsonb_typeof(p_content)<>'object' then
  raise exception 'INVALID_DOCUMENT_PAYLOAD' using errcode='22023';
 end if;
 if p_patient_id is not null and not exists (
  select 1 from patient.records pr
  where pr.id=p_patient_id and pr.organization_id=p_organization_id
 ) then
  raise exception 'PATIENT_NOT_IN_ORGANIZATION' using errcode='23503';
 end if;
 select * into v_template
 from documents.document_templates t
 where t.organization_id=p_organization_id
   and t.document_code=upper(trim(p_document_code))
   and t.enabled
 for update;
 if not found then
  raise exception 'DOCUMENT_TEMPLATE_NOT_FOUND_OR_DISABLED' using errcode='P0002';
 end if;
 select * into v_settings
 from documents.organization_document_settings s
 where s.organization_id=p_organization_id;
 if v_template.category='financial' then
  if nullif(p_content->>'fiscal_document_type','') is null
     or nullif(p_content->>'fiscal_series_code','') is null then
   raise exception 'FISCAL_SERIES_REQUIRED' using errcode='22023';
  end if;
  v_year:=coalesce(nullif(p_content->>'fiscal_year','')::integer,
    extract(year from (now() at time zone coalesce(v_settings.timezone_name,'Africa/Luanda')))::integer);
  select * into v_series
  from documents.fiscal_series fs
  where fs.organization_id=p_organization_id
    and fs.document_type=p_content->>'fiscal_document_type'
    and fs.series_code=upper(trim(p_content->>'fiscal_series_code'))
    and fs.fiscal_year=v_year
    and fs.active
  for update;
  if not found then
   raise exception 'ACTIVE_FISCAL_SERIES_NOT_FOUND' using errcode='P0002';
  end if;
  v_sequence:=v_series.next_number;
  v_series_id:=v_series.id;
  v_series_code:=v_series.series_code;
  v_number:=v_series.series_code||'/'||v_year::text||'/'||lpad(v_sequence::text,6,'0');
  update documents.fiscal_series
   set next_number=next_number+1,updated_at=now(),updated_by=auth.uid()
   where id=v_series.id;
  v_agt_status:='pending';
 else
  v_sequence:=v_template.next_number;
  v_year:=extract(year from (now() at time zone coalesce(v_settings.timezone_name,'Africa/Luanda')))::integer;
  v_series_code:=v_template.numbering_prefix;
  v_number:=v_template.numbering_prefix||'/'||v_year::text||'/'||lpad(v_sequence::text,6,'0');
  update documents.document_templates
   set next_number=next_number+1,updated_at=now(),updated_by=auth.uid()
   where id=v_template.id;
 end if;
 v_snapshot:=jsonb_build_object(
  'organization_id',p_organization_id,
  'document_code',v_template.document_code,
  'document_name',v_template.display_name,
  'category',v_template.category,
  'document_number',v_number,
  'issued_at',now(),
  'template_version',v_template.version,
  'template_config',v_template.template_config,
  'paper_size',v_template.paper_size,
  'orientation',v_template.orientation,
  'institution',coalesce(to_jsonb(v_settings)-'organization_id'-'updated_by','{}'::jsonb),
  'content',p_content
 );
 insert into documents.issued_documents(
  organization_id,template_id,document_code,document_number,document_status,
  patient_id,related_resource_type,related_resource_id,content_snapshot,
  template_version,issued_by,issued_at,series_id,fiscal_year,series_code,
  sequence_number,document_hash,agt_transmission_status
 ) values (
  p_organization_id,v_template.id,v_template.document_code,v_number,'issued',
  p_patient_id,nullif(trim(p_related_resource_type),''),p_related_resource_id,
  v_snapshot,v_template.version,auth.uid(),now(),v_series_id,
  case when v_template.category='financial' then v_year else null end,
  case when v_template.category='financial' then v_series_code else null end,
  v_sequence,md5(v_snapshot::text),v_agt_status
 ) returning id into v_id;
 insert into audit.audit_events(
  organization_id,actor_user_id,event_type,action,resource_type,resource_id,purpose,metadata
 ) values (
  p_organization_id,auth.uid(),'document_issued','issued','issued_document',v_id,
  'Emissão de documento institucional',
  jsonb_build_object('document_code',v_template.document_code,'document_number',v_number,
   'category',v_template.category,'patient_id',p_patient_id,'related_resource_type',p_related_resource_type,
   'related_resource_id',p_related_resource_id,'agt_transmission_status',v_agt_status)
 );
 return jsonb_build_object('id',v_id,'document_code',v_template.document_code,
  'document_number',v_number,'document_status','issued','issued_at',now(),
  'agt_transmission_status',v_agt_status,'content_snapshot',v_snapshot);
end;
$fn$;

create or replace function documents.list_issued_documents_internal(
 p_organization_id uuid,
 p_from timestamptz,
 p_to timestamptz,
 p_document_code text default null,
 p_limit integer default 100,
 p_offset integer default 0
) returns table(
 id uuid, document_code text, document_number text, document_status text,
 patient_id uuid, related_resource_type text, related_resource_id uuid,
 content_snapshot jsonb, template_version integer, issued_by uuid,
 issued_at timestamptz, agt_transmission_status text, document_hash text
)
language plpgsql
security definer
set search_path = ''
as $fn$
begin
 if auth.uid() is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000'; end if;
 if not core.has_org_permission(p_organization_id,'documents.read') then
  raise exception 'PERMISSION_DENIED' using errcode='42501';
 end if;
 if p_from is null or p_to is null or p_to<=p_from or p_to-p_from>interval '5 years' then
  raise exception 'INVALID_DOCUMENT_DATE_RANGE' using errcode='22023';
 end if;
 return query
 select d.id,d.document_code,d.document_number,d.document_status,d.patient_id,
  d.related_resource_type,d.related_resource_id,d.content_snapshot,d.template_version,
  d.issued_by,d.issued_at,d.agt_transmission_status,d.document_hash
 from documents.issued_documents d
 where d.organization_id=p_organization_id
  and d.issued_at>=p_from and d.issued_at<p_to
  and (p_document_code is null or d.document_code=upper(trim(p_document_code)))
 order by d.issued_at desc,d.document_number desc
 limit greatest(1,least(coalesce(p_limit,100),500))
 offset greatest(0,coalesce(p_offset,0));
end;
$fn$;

create or replace function documents.get_document_audit_internal(
 p_organization_id uuid,
 p_from timestamptz,
 p_to timestamptz,
 p_limit integer default 100
) returns table(
 id uuid,event_type text,action text,resource_type text,resource_id uuid,
 purpose text,metadata jsonb,occurred_at timestamptz,actor_user_id uuid
)
language plpgsql
security definer
set search_path = ''
as $fn$
begin
 if auth.uid() is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000'; end if;
 if not (core.has_org_permission(p_organization_id,'documents.read')
      or core.has_org_permission(p_organization_id,'documents.settings.read')) then
  raise exception 'PERMISSION_DENIED' using errcode='42501';
 end if;
 if p_from is null or p_to is null or p_to<=p_from or p_to-p_from>interval '5 years' then
  raise exception 'INVALID_AUDIT_DATE_RANGE' using errcode='22023';
 end if;
 return query
 select a.id,a.event_type,a.action,a.resource_type,a.resource_id,a.purpose,a.metadata,a.occurred_at,a.actor_user_id
 from audit.audit_events a
 where a.organization_id=p_organization_id
  and a.occurred_at>=p_from and a.occurred_at<p_to
  and (a.resource_type in ('issued_document','document_template','document_settings','fiscal_series')
       or a.event_type like 'document%' or a.event_type='fiscal_series')
 order by a.occurred_at desc
 limit greatest(1,least(coalesce(p_limit,100),500));
end;
$fn$;

create or replace function public.api_issue_document(
 p_organization_id uuid,p_document_code text,p_patient_id uuid,
 p_related_resource_type text,p_related_resource_id uuid,p_content jsonb
) returns jsonb
language sql
set search_path = ''
as $fn$
 select documents.issue_document_internal($1,$2,$3,$4,$5,$6);
$fn$;

create or replace function public.api_list_issued_documents(
 p_organization_id uuid,p_from timestamptz,p_to timestamptz,
 p_document_code text default null,p_limit integer default 100,p_offset integer default 0
) returns table(
 id uuid,document_code text,document_number text,document_status text,
 patient_id uuid,related_resource_type text,related_resource_id uuid,
 content_snapshot jsonb,template_version integer,issued_by uuid,
 issued_at timestamptz,agt_transmission_status text,document_hash text
)
language sql
set search_path = ''
as $fn$
 select * from documents.list_issued_documents_internal($1,$2,$3,$4,$5,$6);
$fn$;

create or replace function public.api_get_document_audit(
 p_organization_id uuid,p_from timestamptz,p_to timestamptz,p_limit integer default 100
) returns table(
 id uuid,event_type text,action text,resource_type text,resource_id uuid,
 purpose text,metadata jsonb,occurred_at timestamptz,actor_user_id uuid
)
language sql
set search_path = ''
as $fn$
 select * from documents.get_document_audit_internal($1,$2,$3,$4);
$fn$;

revoke all on function documents.issue_document_internal(uuid,text,uuid,text,uuid,jsonb) from public,anon;
revoke all on function documents.list_issued_documents_internal(uuid,timestamptz,timestamptz,text,integer,integer) from public,anon;
revoke all on function documents.get_document_audit_internal(uuid,timestamptz,timestamptz,integer) from public,anon;
grant usage on schema documents to authenticated;
grant execute on function documents.issue_document_internal(uuid,text,uuid,text,uuid,jsonb) to authenticated;
grant execute on function documents.list_issued_documents_internal(uuid,timestamptz,timestamptz,text,integer,integer) to authenticated;
grant execute on function documents.get_document_audit_internal(uuid,timestamptz,timestamptz,integer) to authenticated;

revoke all on function public.api_issue_document(uuid,text,uuid,text,uuid,jsonb) from public,anon;
revoke all on function public.api_list_issued_documents(uuid,timestamptz,timestamptz,text,integer,integer) from public,anon;
revoke all on function public.api_get_document_audit(uuid,timestamptz,timestamptz,integer) from public,anon;
grant execute on function public.api_issue_document(uuid,text,uuid,text,uuid,jsonb) to authenticated;
grant execute on function public.api_list_issued_documents(uuid,timestamptz,timestamptz,text,integer,integer) to authenticated;
grant execute on function public.api_get_document_audit(uuid,timestamptz,timestamptz,integer) to authenticated;

revoke all on function public.api_save_document_template(uuid,text,text,text,text,bigint,boolean,text,text,jsonb) from public,anon;
revoke all on function public.api_save_document_settings(uuid,jsonb) from public,anon;
revoke all on function public.api_save_fiscal_series(uuid,text,text,integer,bigint,boolean,text,boolean) from public,anon;
grant execute on function public.api_save_document_template(uuid,text,text,text,text,bigint,boolean,text,text,jsonb) to authenticated;
grant execute on function public.api_save_document_settings(uuid,jsonb) to authenticated;
grant execute on function public.api_save_fiscal_series(uuid,text,text,integer,bigint,boolean,text,boolean) to authenticated;
