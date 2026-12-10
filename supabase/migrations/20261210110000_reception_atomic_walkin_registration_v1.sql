-- Atomic creation of a new patient and reception visit.
-- The patient record, demographic details, reception visit and audit event
-- are committed in one PostgreSQL transaction.
create or replace function core.register_reception_walkin_atomic_internal(
 p_organization_id uuid, p_facility_id uuid, p_department_id uuid,
 p_visit_type text, p_patient jsonb, p_visit_reason text
) returns table(reception_visit_id uuid, patient_id uuid, patient_number text, requires_legal_review boolean)
language plpgsql security definer set search_path = ''
as $function$
declare v_patient record; v_visit_id uuid; v_department_type text;
begin
 if auth.uid() is null then raise exception 'Authentication required' using errcode='28000'; end if;
 if not core.has_org_permission(p_organization_id,'reception.queue.manage') then raise exception 'Reception registration permission required' using errcode='42501'; end if;
 if p_visit_type not in ('walk_in','emergency') then raise exception 'Invalid visit type' using errcode='22023'; end if;
 if p_visit_reason is null or length(btrim(p_visit_reason))<3 or length(p_visit_reason)>1000 then raise exception 'Informe o motivo da visita (3 a 1000 caracteres)' using errcode='22023'; end if;
 select d.department_type into v_department_type
 from core.departments d join core.facilities f on f.id=d.facility_id and f.organization_id=d.organization_id
 where d.id=p_department_id and d.facility_id=p_facility_id and d.organization_id=p_organization_id and d.status='active' and f.status='active';
 if v_department_type is null then raise exception 'Departamento/unidade não encontrado ou inactivo' using errcode='P0002'; end if;
 if p_visit_type='emergency' and v_department_type<>'emergency' then raise exception 'Atendimentos de urgência devem ser encaminhados para o departamento de Urgência' using errcode='23514'; end if;
 if p_patient is null or nullif(btrim(p_patient->>'full_name'),'') is null then raise exception 'Os dados do paciente são obrigatórios' using errcode='22023'; end if;
 select * into v_patient from patient.register_patient_complete(
  p_organization_id,p_patient->>'full_name',nullif(p_patient->>'birth_date','')::date,p_patient->>'sex',
  p_patient->>'phone',p_patient->>'email',p_patient->>'preferred_name',coalesce(p_patient->'address','{}'::jsonb),
  p_patient->>'guardian_full_name',coalesce(nullif(p_patient->>'guardian_relationship',''),'unknown'),
  p_patient->>'guardian_phone',p_patient->>'guardian_email',p_patient->>'national_id_type',
  p_patient->>'national_id_number',p_patient->>'nationality',p_patient->>'marital_status',
  p_patient->>'emergency_contact_name',p_patient->>'emergency_contact_phone',
  coalesce(nullif(p_patient->>'preferred_language',''),'pt-AO'));
 insert into patient.reception_visits(organization_id,facility_id,department_id,clinic_id,appointment_id,patient_id,accompanying_guardian_link_id,visit_type,visit_reason,triage_status,queue_status,created_by,updated_by)
 values(p_organization_id,p_facility_id,p_department_id,null,null,v_patient.patient_id,v_patient.guardian_link_id,p_visit_type,btrim(p_visit_reason),case when p_visit_type='emergency' then 'pending' else 'not_required' end,'waiting',auth.uid(),auth.uid())
 returning id into v_visit_id;
 insert into patient.reception_visit_events(organization_id,reception_visit_id,event_type,new_status,actor_user_id,metadata)
 values(p_organization_id,v_visit_id,case when p_visit_type='emergency' then 'emergency_arrival' else 'walk_in_registered' end,'waiting',auth.uid(),jsonb_build_object('visit_type',p_visit_type,'department_id',p_department_id,'atomic_patient_registration',true));
 return query select v_visit_id,v_patient.patient_id,v_patient.patient_number,coalesce(v_patient.requires_legal_review,false);
end;
$function$;

create or replace function public.api_register_reception_walkin_atomic(
 p_organization_id uuid,p_facility_id uuid,p_department_id uuid,p_visit_type text,p_patient jsonb,p_visit_reason text
) returns table(reception_visit_id uuid,patient_id uuid,patient_number text,requires_legal_review boolean)
language sql security invoker set search_path=''
as $function$ select * from core.register_reception_walkin_atomic_internal($1,$2,$3,$4,$5,$6); $function$;

revoke all on function core.register_reception_walkin_atomic_internal(uuid,uuid,uuid,text,jsonb,text) from public,anon;
grant execute on function core.register_reception_walkin_atomic_internal(uuid,uuid,uuid,text,jsonb,text) to authenticated;
revoke all on function public.api_register_reception_walkin_atomic(uuid,uuid,uuid,text,jsonb,text) from public,anon;
grant execute on function public.api_register_reception_walkin_atomic(uuid,uuid,uuid,text,jsonb,text) to authenticated;
