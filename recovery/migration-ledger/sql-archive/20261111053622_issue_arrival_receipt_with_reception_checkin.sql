
create or replace function patient.register_reception_arrival_with_document_internal(
 p_appointment_id uuid,p_guardian_link_id uuid default null,p_reception_note text default null
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
 v_visit_id uuid;
 v_visit patient.reception_visits%rowtype;
 v_patient_name text;
 v_patient_number text;
 v_clinic_name text;
 v_document jsonb;
 v_existing documents.issued_documents%rowtype;
begin
 if auth.uid() is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000'; end if;
 v_visit_id:=patient.register_reception_arrival(p_appointment_id,p_guardian_link_id,p_reception_note);
 select * into v_visit from patient.reception_visits rv where rv.id=v_visit_id;
 if not found then raise exception 'RECEPTION_VISIT_NOT_FOUND' using errcode='P0002'; end if;
 if not core.has_org_permission(v_visit.organization_id,'reception.queue.manage') then
  raise exception 'RECEPTION_QUEUE_MANAGE_PERMISSION_REQUIRED' using errcode='42501';
 end if;
 select coalesce(pr.preferred_name,pr.full_name),pr.patient_number
 into v_patient_name,v_patient_number
 from patient.records pr where pr.id=v_visit.patient_id and pr.organization_id=v_visit.organization_id;
 select c.name into v_clinic_name from psychology.clinics c
 where c.id=v_visit.clinic_id and c.organization_id=v_visit.organization_id;
 select * into v_existing from documents.issued_documents d
 where d.organization_id=v_visit.organization_id and d.related_resource_type='reception_visit'
  and d.related_resource_id=v_visit.id and d.document_code='COMPROVATIVO_CHEGADA'
 order by d.issued_at desc limit 1;
 if found then
  v_document:=jsonb_build_object('id',v_existing.id,'document_code',v_existing.document_code,
   'document_number',v_existing.document_number,'document_status',v_existing.document_status,
   'issued_at',v_existing.issued_at,'agt_transmission_status',v_existing.agt_transmission_status,
   'content_snapshot',v_existing.content_snapshot);
 else
  v_document:=documents.issue_document_internal(v_visit.organization_id,'COMPROVATIVO_CHEGADA',
   v_visit.patient_id,'reception_visit',v_visit.id,
   jsonb_build_object('document_title','Comprovativo de chegada',
    'patient_name',v_patient_name,'patient_number',v_patient_number,
    'reception_visit_id',v_visit.id,'clinic_name',v_clinic_name,
    'arrived_at',v_visit.arrived_at,'appointment_id',p_appointment_id,
    'reception_note',v_visit.reception_note));
 end if;
 return jsonb_build_object('reception_visit_id',v_visit.id,'document',v_document);
end;
$fn$;

create or replace function public.api_register_reception_arrival_with_document(
 p_appointment_id uuid,p_guardian_link_id uuid default null,p_reception_note text default null
) returns jsonb
language sql
set search_path = ''
as $fn$
 select patient.register_reception_arrival_with_document_internal($1,$2,$3);
$fn$;

revoke all on function patient.register_reception_arrival_with_document_internal(uuid,uuid,text) from public,anon;
grant execute on function patient.register_reception_arrival_with_document_internal(uuid,uuid,text) to authenticated;
revoke all on function public.api_register_reception_arrival_with_document(uuid,uuid,text) from public,anon;
grant execute on function public.api_register_reception_arrival_with_document(uuid,uuid,text) to authenticated;
