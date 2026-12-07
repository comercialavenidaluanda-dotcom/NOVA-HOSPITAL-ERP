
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
 v_has_full_issue_permission boolean;
begin
 if auth.uid() is null then
  raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000';
 end if;
 if p_organization_id is null then
  raise exception 'INVALID_ORGANIZATION' using errcode='22023';
 end if;
 if coalesce(length(trim(p_document_code)),0)<2 or jsonb_typeof(p_content)<>'object' then
  raise exception 'INVALID_DOCUMENT_PAYLOAD' using errcode='22023';
 end if;
 if p_patient_id is not null and not exists (
  select 1 from patient.records pr where pr.id=p_patient_id and pr.organization_id=p_organization_id
 ) then
  raise exception 'PATIENT_NOT_IN_ORGANIZATION' using errcode='23503';
 end if;
 select * into v_template
 from documents.document_templates t
 where t.organization_id=p_organization_id
  and t.document_code=upper(trim(p_document_code)) and t.enabled
 for update;
 if not found then raise exception 'DOCUMENT_TEMPLATE_NOT_FOUND_OR_DISABLED' using errcode='P0002'; end if;

 v_has_full_issue_permission:=core.has_org_permission(p_organization_id,'documents.issue');
 if not v_has_full_issue_permission then
  if v_template.document_code not in ('GUIA_TRANSFERENCIA','COMPROVATIVO_CHEGADA')
     or not core.has_org_permission(p_organization_id,'reception.queue.manage') then
   raise exception 'PERMISSION_DENIED' using errcode='42501';
  end if;
 end if;

 select * into v_settings from documents.organization_document_settings s
 where s.organization_id=p_organization_id;
 if v_template.category='financial' then
  if not v_has_full_issue_permission then raise exception 'FISCAL_DOCUMENT_ISSUE_PERMISSION_REQUIRED' using errcode='42501'; end if;
  if nullif(p_content->>'fiscal_document_type','') is null or nullif(p_content->>'fiscal_series_code','') is null then
   raise exception 'FISCAL_SERIES_REQUIRED' using errcode='22023';
  end if;
  v_year:=coalesce(nullif(p_content->>'fiscal_year','')::integer,
   extract(year from (now() at time zone coalesce(v_settings.timezone_name,'Africa/Luanda')))::integer);
  select * into v_series from documents.fiscal_series fs
  where fs.organization_id=p_organization_id and fs.document_type=p_content->>'fiscal_document_type'
   and fs.series_code=upper(trim(p_content->>'fiscal_series_code')) and fs.fiscal_year=v_year and fs.active
  for update;
  if not found then raise exception 'ACTIVE_FISCAL_SERIES_NOT_FOUND' using errcode='P0002'; end if;
  v_sequence:=v_series.next_number;v_series_id:=v_series.id;v_series_code:=v_series.series_code;
  v_number:=v_series.series_code||'/'||v_year::text||'/'||lpad(v_sequence::text,6,'0');
  update documents.fiscal_series set next_number=next_number+1,updated_at=now(),updated_by=auth.uid() where id=v_series.id;
  v_agt_status:='pending';
 else
  v_sequence:=v_template.next_number;
  v_year:=extract(year from (now() at time zone coalesce(v_settings.timezone_name,'Africa/Luanda')))::integer;
  v_series_code:=v_template.numbering_prefix;
  v_number:=v_template.numbering_prefix||'/'||v_year::text||'/'||lpad(v_sequence::text,6,'0');
  update documents.document_templates set next_number=next_number+1,updated_at=now(),updated_by=auth.uid() where id=v_template.id;
 end if;
 v_snapshot:=jsonb_build_object(
  'organization_id',p_organization_id,'document_code',v_template.document_code,
  'document_name',v_template.display_name,'category',v_template.category,
  'document_number',v_number,'issued_at',now(),'template_version',v_template.version,
  'template_config',v_template.template_config,'paper_size',v_template.paper_size,
  'orientation',v_template.orientation,
  'institution',coalesce(to_jsonb(v_settings)-'organization_id'-'updated_by','{}'::jsonb),
  'content',p_content
 );
 insert into documents.issued_documents(
  organization_id,template_id,document_code,document_number,document_status,patient_id,
  related_resource_type,related_resource_id,content_snapshot,template_version,issued_by,issued_at,
  series_id,fiscal_year,series_code,sequence_number,document_hash,agt_transmission_status
 ) values (
  p_organization_id,v_template.id,v_template.document_code,v_number,'issued',p_patient_id,
  nullif(trim(p_related_resource_type),''),p_related_resource_id,v_snapshot,v_template.version,
  auth.uid(),now(),v_series_id,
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

create or replace function patient.transfer_reception_visit_internal(
 p_reception_visit_id uuid,p_new_department_id uuid,p_transfer_reason text
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
 v_visit patient.reception_visits%rowtype;
 v_old_department text;
 v_new_department text;
 v_patient_name text;
 v_patient_number text;
 v_document jsonb;
begin
 if auth.uid() is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000'; end if;
 select * into v_visit from patient.reception_visits where id=p_reception_visit_id for update;
 if not found then raise exception 'RECEPTION_VISIT_NOT_FOUND' using errcode='P0002'; end if;
 if not core.has_org_permission(v_visit.organization_id,'reception.queue.manage') then
  raise exception 'RECEPTION_QUEUE_MANAGE_PERMISSION_REQUIRED' using errcode='42501';
 end if;
 if v_visit.queue_status in ('completed','cancelled') then raise exception 'CLOSED_RECEPTION_VISIT_CANNOT_BE_TRANSFERRED' using errcode='23514'; end if;
 if v_visit.triage_status='pending' then raise exception 'PENDING_TRIAGE_MUST_BE_COMPLETED_BEFORE_TRANSFER' using errcode='23514'; end if;
 if coalesce(length(trim(p_transfer_reason)),0)<3 or length(p_transfer_reason)>1000 then raise exception 'TRANSFER_REASON_REQUIRED' using errcode='22023'; end if;
 select d.name into v_old_department from core.departments d where d.id=v_visit.department_id and d.organization_id=v_visit.organization_id;
 select d.name into v_new_department from core.departments d
 join core.facilities f on f.id=d.facility_id and f.organization_id=d.organization_id
 where d.id=p_new_department_id and d.organization_id=v_visit.organization_id
  and d.facility_id=v_visit.facility_id and d.status='active' and f.status='active';
 if v_new_department is null then raise exception 'DESTINATION_DEPARTMENT_NOT_FOUND_OR_INACTIVE' using errcode='P0002'; end if;
 if p_new_department_id=v_visit.department_id then raise exception 'DESTINATION_DEPARTMENT_MUST_BE_DIFFERENT' using errcode='22023'; end if;
 select coalesce(pr.preferred_name,pr.full_name),pr.patient_number into v_patient_name,v_patient_number
 from patient.records pr where pr.id=v_visit.patient_id and pr.organization_id=v_visit.organization_id;
 update patient.reception_visits set department_id=p_new_department_id,queue_status='waiting',
  reception_note=concat_ws(E'\n',nullif(reception_note,''),'Transferência: '||trim(p_transfer_reason)),
  updated_by=auth.uid(),updated_at=now() where id=v_visit.id;
 insert into patient.reception_visit_events(organization_id,reception_visit_id,event_type,old_status,new_status,actor_user_id,metadata)
 values(v_visit.organization_id,v_visit.id,'transferred',v_visit.queue_status,'waiting',auth.uid(),
  jsonb_build_object('from_department_id',v_visit.department_id,'from_department',v_old_department,
   'to_department_id',p_new_department_id,'to_department',v_new_department,'transfer_reason',trim(p_transfer_reason)));
 v_document:=documents.issue_document_internal(v_visit.organization_id,'GUIA_TRANSFERENCIA',v_visit.patient_id,
  'reception_visit',v_visit.id,jsonb_build_object('document_title','Guia de transferência interna',
   'patient_name',v_patient_name,'patient_number',v_patient_number,'reception_visit_id',v_visit.id,
   'from_department',coalesce(v_old_department,'Não definido'),'to_department',v_new_department,
   'transfer_reason',trim(p_transfer_reason),'transferred_at',now(),'transferred_by',auth.uid()));
 return jsonb_build_object('reception_visit_id',v_visit.id,'new_department_id',p_new_department_id,
  'new_department',v_new_department,'queue_status','waiting','document',v_document);
end;
$fn$;
