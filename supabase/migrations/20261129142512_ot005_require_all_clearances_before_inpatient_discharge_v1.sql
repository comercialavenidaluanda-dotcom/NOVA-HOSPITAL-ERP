create or replace function hospital.discharge_inpatient(
 p_organization_id uuid,
 p_admission_id uuid,
 p_discharge_destination text,
 p_discharge_summary text
) returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_user_id uuid:=auth.uid();
 v_admission hospital.inpatient_admissions%rowtype;
 v_clearance hospital.inpatient_discharge_clearances%rowtype;
 v_movement_id uuid;
begin
 if v_user_id is null then raise exception 'Authentication required'; end if;
 if p_discharge_summary is null or length(btrim(p_discharge_summary))<10 or length(p_discharge_summary)>5000 then
  raise exception 'Discharge summary must contain between 10 and 5000 characters';
 end if;
 if p_discharge_destination is not null and length(p_discharge_destination)>200 then
  raise exception 'Discharge destination cannot exceed 200 characters';
 end if;
 select * into v_admission from hospital.inpatient_admissions
 where id=p_admission_id and organization_id=p_organization_id for update;
 if not found or v_admission.status<>'admitted' then raise exception 'Active inpatient admission not found'; end if;
 if not core.has_org_permission(p_organization_id,'hospital.inpatient.discharge')
  or not core.has_facility_department_access(p_organization_id,v_admission.facility_id,v_admission.department_id) then
  raise exception 'Insufficient permission for inpatient discharge';
 end if;
 select * into v_clearance from hospital.inpatient_discharge_clearances
 where admission_id=p_admission_id and organization_id=p_organization_id for update;
 if not found or v_clearance.clinical_cleared_at is null
  or v_clearance.nursing_cleared_at is null or v_clearance.medication_reconciled_at is null then
  raise exception 'Discharge blocked: clinical, nursing and medication clearances are required';
 end if;
 perform set_config('hospital.internal_bed_state_change','on',true);
 update hospital.beds set status='cleaning',updated_at=now()
 where id=v_admission.current_bed_id and organization_id=p_organization_id and status='occupied';
 if not found then raise exception 'Current bed state is inconsistent'; end if;
 update hospital.inpatient_admissions
 set status='discharged',current_bed_id=null,current_ward_id=null,discharged_at=now(),
     discharge_destination=nullif(btrim(p_discharge_destination),''),discharge_summary=btrim(p_discharge_summary),
     discharged_by=v_user_id,updated_at=now()
 where id=p_admission_id and organization_id=p_organization_id;
 insert into hospital.inpatient_bed_movements
 (organization_id,facility_id,department_id,admission_id,from_bed_id,from_ward_id,movement_type,reason,moved_by)
 values(p_organization_id,v_admission.facility_id,v_admission.department_id,p_admission_id,
        v_admission.current_bed_id,v_admission.current_ward_id,'discharge_release','Alta hospitalar',v_user_id)
 returning id into v_movement_id;
 insert into hospital.inpatient_events
 (organization_id,facility_id,department_id,admission_id,event_type,previous_status,new_status,event_data,actor_user_id)
 values(p_organization_id,v_admission.facility_id,v_admission.department_id,p_admission_id,'discharged',
        'admitted','discharged',jsonb_build_object('destination',nullif(btrim(p_discharge_destination),'')),v_user_id);
 return v_movement_id;
end;
$function$;
revoke all on function hospital.discharge_inpatient(uuid,uuid,text,text) from public,anon;
grant execute on function hospital.discharge_inpatient(uuid,uuid,text,text) to authenticated;
