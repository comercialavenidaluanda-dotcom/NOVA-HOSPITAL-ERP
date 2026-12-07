
insert into documents.document_templates
 (organization_id,document_code,display_name,category,numbering_prefix,next_number,enabled,paper_size,orientation,template_config)
select o.id,v.code,v.name,v.category,v.prefix,1,true,'A4','portrait',v.config
from core.organizations o
cross join (values
 ('COMPROVATIVO_CHEGADA','Comprovativo de chegada','administrative','REC',
  '{"show_logo":true,"show_header":true,"show_patient":true,"show_department":true,"show_professional":false,"show_signature":true,"show_footer":true,"show_qr":false}'::jsonb),
 ('GUIA_TRANSFERENCIA','Guia de transferência interna','transfer','GT',
  '{"show_logo":true,"show_header":true,"show_patient":true,"show_department":true,"show_professional":true,"show_signature":true,"show_footer":true,"show_qr":false}'::jsonb),
 ('RELATORIO_RECEPCAO','Relatório de recepção','report','RCP',
  '{"show_logo":true,"show_header":true,"show_patient":false,"show_department":true,"show_professional":false,"show_signature":true,"show_footer":true,"show_qr":false}'::jsonb)
) as v(code,name,category,prefix,config)
on conflict (organization_id,document_code) do nothing;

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
 select * into v_visit from patient.reception_visits
 where id=p_reception_visit_id for update;
 if not found then raise exception 'RECEPTION_VISIT_NOT_FOUND' using errcode='P0002'; end if;
 if not core.has_org_permission(v_visit.organization_id,'reception.queue.manage')
    or not core.has_org_permission(v_visit.organization_id,'documents.issue') then
  raise exception 'RECEPTION_AND_DOCUMENT_ISSUE_PERMISSIONS_REQUIRED' using errcode='42501';
 end if;
 if v_visit.queue_status in ('completed','cancelled') then
  raise exception 'CLOSED_RECEPTION_VISIT_CANNOT_BE_TRANSFERRED' using errcode='23514';
 end if;
 if v_visit.triage_status='pending' then
  raise exception 'PENDING_TRIAGE_MUST_BE_COMPLETED_BEFORE_TRANSFER' using errcode='23514';
 end if;
 if coalesce(length(trim(p_transfer_reason)),0)<3 or length(p_transfer_reason)>1000 then
  raise exception 'TRANSFER_REASON_REQUIRED' using errcode='22023';
 end if;
 select d.name into v_old_department from core.departments d
 where d.id=v_visit.department_id and d.organization_id=v_visit.organization_id;
 select d.name into v_new_department from core.departments d
 join core.facilities f on f.id=d.facility_id and f.organization_id=d.organization_id
 where d.id=p_new_department_id and d.organization_id=v_visit.organization_id
  and d.facility_id=v_visit.facility_id and d.status='active' and f.status='active';
 if v_new_department is null then
  raise exception 'DESTINATION_DEPARTMENT_NOT_FOUND_OR_INACTIVE' using errcode='P0002';
 end if;
 if p_new_department_id=v_visit.department_id then
  raise exception 'DESTINATION_DEPARTMENT_MUST_BE_DIFFERENT' using errcode='22023';
 end if;
 select coalesce(pr.preferred_name,pr.full_name),pr.patient_number
 into v_patient_name,v_patient_number
 from patient.records pr where pr.id=v_visit.patient_id and pr.organization_id=v_visit.organization_id;
 update patient.reception_visits
 set department_id=p_new_department_id,queue_status='waiting',
  reception_note=concat_ws(E'\n',nullif(reception_note,''),'Transferência: '||trim(p_transfer_reason)),
  updated_by=auth.uid(),updated_at=now()
 where id=v_visit.id;
 insert into patient.reception_visit_events(
  organization_id,reception_visit_id,event_type,old_status,new_status,actor_user_id,metadata
 ) values (
  v_visit.organization_id,v_visit.id,'transferred',v_visit.queue_status,'waiting',auth.uid(),
  jsonb_build_object('from_department_id',v_visit.department_id,'from_department',v_old_department,
   'to_department_id',p_new_department_id,'to_department',v_new_department,
   'transfer_reason',trim(p_transfer_reason))
 );
 v_document:=documents.issue_document_internal(
  v_visit.organization_id,'GUIA_TRANSFERENCIA',v_visit.patient_id,
  'reception_visit',v_visit.id,
  jsonb_build_object('document_title','Guia de transferência interna',
   'patient_name',v_patient_name,'patient_number',v_patient_number,
   'reception_visit_id',v_visit.id,'from_department',coalesce(v_old_department,'Não definido'),
   'to_department',v_new_department,'transfer_reason',trim(p_transfer_reason),
   'transferred_at',now(),'transferred_by',auth.uid())
 );
 return jsonb_build_object('reception_visit_id',v_visit.id,'new_department_id',p_new_department_id,
  'new_department',v_new_department,'queue_status','waiting','document',v_document);
end;
$fn$;

create or replace function patient.get_reception_visit_events_internal(p_reception_visit_id uuid)
returns table(
 id uuid,event_type text,old_status text,new_status text,actor_user_id uuid,
 metadata jsonb,occurred_at timestamptz
)
language plpgsql
security definer
set search_path = ''
as $fn$
declare v_org uuid;
begin
 if auth.uid() is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000'; end if;
 select rv.organization_id into v_org from patient.reception_visits rv where rv.id=p_reception_visit_id;
 if v_org is null then raise exception 'RECEPTION_VISIT_NOT_FOUND' using errcode='P0002'; end if;
 if not (core.has_org_permission(v_org,'reception.queue.read') or core.has_org_permission(v_org,'reception.queue.manage')) then
  raise exception 'PERMISSION_DENIED' using errcode='42501';
 end if;
 return query select e.id,e.event_type,e.old_status,e.new_status,e.actor_user_id,e.metadata,e.occurred_at
 from patient.reception_visit_events e
 where e.reception_visit_id=p_reception_visit_id and e.organization_id=v_org
 order by e.occurred_at asc;
end;
$fn$;

create or replace function public.api_transfer_reception_visit(
 p_reception_visit_id uuid,p_new_department_id uuid,p_transfer_reason text
) returns jsonb
language sql
set search_path = ''
as $fn$
 select patient.transfer_reception_visit_internal($1,$2,$3);
$fn$;

create or replace function public.api_get_reception_visit_events(p_reception_visit_id uuid)
returns table(
 id uuid,event_type text,old_status text,new_status text,actor_user_id uuid,
 metadata jsonb,occurred_at timestamptz
)
language sql
set search_path = ''
as $fn$
 select * from patient.get_reception_visit_events_internal($1);
$fn$;

revoke all on function patient.transfer_reception_visit_internal(uuid,uuid,text) from public,anon;
revoke all on function patient.get_reception_visit_events_internal(uuid) from public,anon;
grant execute on function patient.transfer_reception_visit_internal(uuid,uuid,text) to authenticated;
grant execute on function patient.get_reception_visit_events_internal(uuid) to authenticated;
revoke all on function public.api_transfer_reception_visit(uuid,uuid,text) from public,anon;
revoke all on function public.api_get_reception_visit_events(uuid) from public,anon;
grant execute on function public.api_transfer_reception_visit(uuid,uuid,text) to authenticated;
grant execute on function public.api_get_reception_visit_events(uuid) to authenticated;
