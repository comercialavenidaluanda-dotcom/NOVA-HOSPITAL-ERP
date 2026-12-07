
create or replace function hospital.guard_bed_operational_status()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' and new.status <> 'available' then
    raise exception 'New beds must start as available';
  end if;
  if tg_op = 'UPDATE' and new.status is distinct from old.status
     and coalesce(current_setting('hospital.internal_bed_state_change', true),'off') <> 'on' then
    raise exception 'Bed status can only be changed by inpatient workflow operations';
  end if;
  if tg_op = 'UPDATE' and old.status = 'occupied' and new.is_active = false then
    raise exception 'An occupied bed cannot be deactivated';
  end if;
  return new;
end;
$$;
create trigger beds_operational_status_guard
before insert or update of status,is_active on hospital.beds
for each row execute function hospital.guard_bed_operational_status();

revoke insert,update on hospital.beds from authenticated;
grant insert (organization_id,facility_id,department_id,ward_id,room_id,bed_code,label,bed_type,is_active,notes,created_by)
on hospital.beds to authenticated;
grant update (room_id,bed_code,label,bed_type,is_active,notes,updated_at)
on hospital.beds to authenticated;

create or replace function hospital.admit_inpatient(
 p_organization_id uuid,
 p_facility_id uuid,
 p_department_id uuid,
 p_patient_id uuid,
 p_bed_id uuid,
 p_admission_number text,
 p_admission_reason text,
 p_admission_type text default 'elective',
 p_attending_professional_id uuid default null,
 p_encounter_id uuid default null,
 p_expected_discharge_at timestamptz default null
) returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
 v_user_id uuid := auth.uid();
 v_ward_id uuid;
 v_bed_status text;
 v_admission_id uuid;
begin
 if v_user_id is null then raise exception 'Authentication required'; end if;
 if not core.has_org_permission(p_organization_id,'hospital.inpatient.manage')
    or not core.has_facility_department_access(p_organization_id,p_facility_id,p_department_id) then
   raise exception 'Insufficient permission for inpatient admission';
 end if;
 if p_admission_number is null or length(btrim(p_admission_number)) < 3 then
   raise exception 'Admission number is required';
 end if;
 if p_admission_reason is null or length(btrim(p_admission_reason)) < 3 then
   raise exception 'Admission reason is required';
 end if;
 perform 1 from patient.records pr
  where pr.id=p_patient_id and pr.organization_id=p_organization_id and pr.record_status='active';
 if not found then raise exception 'Active patient not found in this organization'; end if;
 select b.ward_id,b.status into v_ward_id,v_bed_status
 from hospital.beds b
 join hospital.wards w on w.id=b.ward_id and w.organization_id=b.organization_id and w.facility_id=b.facility_id and w.department_id=b.department_id
 join hospital.rooms r on r.id=b.room_id and r.organization_id=b.organization_id and r.facility_id=b.facility_id and r.department_id=b.department_id and r.ward_id=b.ward_id
 where b.id=p_bed_id and b.organization_id=p_organization_id and b.facility_id=p_facility_id
   and b.department_id=p_department_id and b.is_active and w.status='active' and r.status='active'
 for update of b;
 if not found or v_bed_status <> 'available' then raise exception 'Selected bed is unavailable'; end if;
 if p_attending_professional_id is not null and not exists (
   select 1 from hospital.professionals hp where hp.id=p_attending_professional_id
   and hp.organization_id=p_organization_id and hp.facility_id=p_facility_id
   and hp.department_id=p_department_id and hp.status='active'
 ) then raise exception 'Attending professional is not active in this facility and department'; end if;
 if p_encounter_id is not null and not exists (
   select 1 from clinical.encounters ce where ce.id=p_encounter_id
   and ce.organization_id=p_organization_id and ce.facility_id=p_facility_id
   and ce.department_id=p_department_id and ce.patient_id=p_patient_id
   and ce.encounter_type='inpatient' and ce.status in ('open','in_progress','on_hold')
 ) then raise exception 'Encounter must be an open inpatient encounter for this patient'; end if;
 perform set_config('hospital.internal_bed_state_change','on',true);
 insert into hospital.inpatient_admissions(
   organization_id,facility_id,department_id,patient_id,encounter_id,attending_professional_id,
   admission_number,admission_type,admission_reason,current_bed_id,current_ward_id,
   expected_discharge_at,admitted_by
 ) values (
   p_organization_id,p_facility_id,p_department_id,p_patient_id,p_encounter_id,p_attending_professional_id,
   btrim(p_admission_number),p_admission_type,btrim(p_admission_reason),p_bed_id,v_ward_id,
   p_expected_discharge_at,v_user_id
 ) returning id into v_admission_id;
 update hospital.beds set status='occupied',updated_at=now() where id=p_bed_id and organization_id=p_organization_id;
 insert into hospital.inpatient_bed_movements(
  organization_id,facility_id,department_id,admission_id,to_bed_id,to_ward_id,movement_type,reason,moved_by
 ) values (p_organization_id,p_facility_id,p_department_id,v_admission_id,p_bed_id,v_ward_id,'initial_assignment','Admissão inicial',v_user_id);
 insert into hospital.inpatient_events(
  organization_id,facility_id,department_id,admission_id,event_type,new_status,event_data,actor_user_id
 ) values (p_organization_id,p_facility_id,p_department_id,v_admission_id,'admitted','admitted',
   jsonb_build_object('bed_id',p_bed_id,'ward_id',v_ward_id),v_user_id);
 return v_admission_id;
end;
$$;

create or replace function hospital.transfer_inpatient(
 p_organization_id uuid,
 p_admission_id uuid,
 p_to_bed_id uuid,
 p_reason text
) returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
 v_user_id uuid := auth.uid();
 v_admission hospital.inpatient_admissions%rowtype;
 v_to_ward_id uuid;
 v_to_status text;
 v_movement_id uuid;
begin
 if v_user_id is null then raise exception 'Authentication required'; end if;
 select * into v_admission from hospital.inpatient_admissions
 where id=p_admission_id and organization_id=p_organization_id for update;
 if not found or v_admission.status <> 'admitted' then raise exception 'Active inpatient admission not found'; end if;
 if not core.has_org_permission(p_organization_id,'hospital.inpatient.transfer')
    or not core.has_facility_department_access(p_organization_id,v_admission.facility_id,v_admission.department_id) then
   raise exception 'Insufficient permission for inpatient transfer';
 end if;
 if p_to_bed_id=v_admission.current_bed_id then raise exception 'Destination bed is the current bed'; end if;
 select b.ward_id,b.status into v_to_ward_id,v_to_status
 from hospital.beds b
 join hospital.wards w on w.id=b.ward_id and w.organization_id=b.organization_id and w.facility_id=b.facility_id and w.department_id=b.department_id
 join hospital.rooms r on r.id=b.room_id and r.organization_id=b.organization_id and r.facility_id=b.facility_id and r.department_id=b.department_id and r.ward_id=b.ward_id
 where b.id=p_to_bed_id and b.organization_id=p_organization_id and b.facility_id=v_admission.facility_id
 and b.department_id=v_admission.department_id and b.is_active and w.status='active' and r.status='active'
 for update of b;
 if not found or v_to_status <> 'available' then raise exception 'Destination bed is unavailable'; end if;
 perform set_config('hospital.internal_bed_state_change','on',true);
 update hospital.beds set status='cleaning',updated_at=now()
 where id=v_admission.current_bed_id and organization_id=p_organization_id and status='occupied';
 if not found then raise exception 'Current bed state is inconsistent'; end if;
 update hospital.beds set status='occupied',updated_at=now() where id=p_to_bed_id and organization_id=p_organization_id;
 update hospital.inpatient_admissions set current_bed_id=p_to_bed_id,current_ward_id=v_to_ward_id,updated_at=now()
 where id=p_admission_id and organization_id=p_organization_id;
 insert into hospital.inpatient_bed_movements(
  organization_id,facility_id,department_id,admission_id,from_bed_id,from_ward_id,to_bed_id,to_ward_id,movement_type,reason,moved_by
 ) values (p_organization_id,v_admission.facility_id,v_admission.department_id,p_admission_id,
  v_admission.current_bed_id,v_admission.current_ward_id,p_to_bed_id,v_to_ward_id,'transfer',nullif(btrim(p_reason),''),v_user_id)
 returning id into v_movement_id;
 insert into hospital.inpatient_events(
  organization_id,facility_id,department_id,admission_id,event_type,event_data,actor_user_id
 ) values (p_organization_id,v_admission.facility_id,v_admission.department_id,p_admission_id,'transferred',
  jsonb_build_object('from_bed_id',v_admission.current_bed_id,'to_bed_id',p_to_bed_id,'reason',p_reason),v_user_id);
 return v_movement_id;
end;
$$;

create or replace function hospital.discharge_inpatient(
 p_organization_id uuid,
 p_admission_id uuid,
 p_discharge_destination text,
 p_discharge_summary text
) returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
 v_user_id uuid := auth.uid();
 v_admission hospital.inpatient_admissions%rowtype;
 v_movement_id uuid;
begin
 if v_user_id is null then raise exception 'Authentication required'; end if;
 select * into v_admission from hospital.inpatient_admissions
 where id=p_admission_id and organization_id=p_organization_id for update;
 if not found or v_admission.status <> 'admitted' then raise exception 'Active inpatient admission not found'; end if;
 if not core.has_org_permission(p_organization_id,'hospital.inpatient.discharge')
    or not core.has_facility_department_access(p_organization_id,v_admission.facility_id,v_admission.department_id) then
   raise exception 'Insufficient permission for inpatient discharge';
 end if;
 perform set_config('hospital.internal_bed_state_change','on',true);
 update hospital.beds set status='cleaning',updated_at=now()
 where id=v_admission.current_bed_id and organization_id=p_organization_id and status='occupied';
 if not found then raise exception 'Current bed state is inconsistent'; end if;
 update hospital.inpatient_admissions set status='discharged',current_bed_id=null,current_ward_id=null,
  discharged_at=now(),discharge_destination=nullif(btrim(p_discharge_destination),''), 
  discharge_summary=nullif(btrim(p_discharge_summary),''),discharged_by=v_user_id,updated_at=now()
 where id=p_admission_id and organization_id=p_organization_id;
 insert into hospital.inpatient_bed_movements(
  organization_id,facility_id,department_id,admission_id,from_bed_id,from_ward_id,movement_type,reason,moved_by
 ) values (p_organization_id,v_admission.facility_id,v_admission.department_id,p_admission_id,
  v_admission.current_bed_id,v_admission.current_ward_id,'discharge_release','Alta hospitalar',v_user_id)
 returning id into v_movement_id;
 insert into hospital.inpatient_events(
  organization_id,facility_id,department_id,admission_id,event_type,previous_status,new_status,event_data,actor_user_id
 ) values (p_organization_id,v_admission.facility_id,v_admission.department_id,p_admission_id,'discharged','admitted','discharged',
  jsonb_build_object('destination',p_discharge_destination),v_user_id);
 return v_movement_id;
end;
$$;

revoke all on function hospital.admit_inpatient(uuid,uuid,uuid,uuid,uuid,text,text,text,uuid,uuid,timestamptz) from public,anon;
revoke all on function hospital.transfer_inpatient(uuid,uuid,uuid,text) from public,anon;
revoke all on function hospital.discharge_inpatient(uuid,uuid,text,text) from public,anon;
grant execute on function hospital.admit_inpatient(uuid,uuid,uuid,uuid,uuid,text,text,text,uuid,uuid,timestamptz) to authenticated;
grant execute on function hospital.transfer_inpatient(uuid,uuid,uuid,text) to authenticated;
grant execute on function hospital.discharge_inpatient(uuid,uuid,text,text) to authenticated;
