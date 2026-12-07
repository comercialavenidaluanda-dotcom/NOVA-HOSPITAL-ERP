
drop policy inpatient_wards_manage on hospital.wards;
create policy inpatient_wards_insert on hospital.wards for insert to authenticated
with check(core.has_org_permission(organization_id,'hospital.wards.manage') and core.has_facility_department_access(organization_id,facility_id,department_id));
create policy inpatient_wards_update on hospital.wards for update to authenticated
using(core.has_org_permission(organization_id,'hospital.wards.manage') and core.has_facility_department_access(organization_id,facility_id,department_id))
with check(core.has_org_permission(organization_id,'hospital.wards.manage') and core.has_facility_department_access(organization_id,facility_id,department_id));
create policy inpatient_wards_delete on hospital.wards for delete to authenticated
using(core.has_org_permission(organization_id,'hospital.wards.manage') and core.has_facility_department_access(organization_id,facility_id,department_id));

drop policy inpatient_rooms_manage on hospital.rooms;
create policy inpatient_rooms_insert on hospital.rooms for insert to authenticated
with check(core.has_org_permission(organization_id,'hospital.rooms.manage') and core.has_facility_department_access(organization_id,facility_id,department_id));
create policy inpatient_rooms_update on hospital.rooms for update to authenticated
using(core.has_org_permission(organization_id,'hospital.rooms.manage') and core.has_facility_department_access(organization_id,facility_id,department_id))
with check(core.has_org_permission(organization_id,'hospital.rooms.manage') and core.has_facility_department_access(organization_id,facility_id,department_id));
create policy inpatient_rooms_delete on hospital.rooms for delete to authenticated
using(core.has_org_permission(organization_id,'hospital.rooms.manage') and core.has_facility_department_access(organization_id,facility_id,department_id));

drop policy inpatient_beds_manage on hospital.beds;
create policy inpatient_beds_insert on hospital.beds for insert to authenticated
with check(core.has_org_permission(organization_id,'hospital.beds.manage') and core.has_facility_department_access(organization_id,facility_id,department_id));
create policy inpatient_beds_update on hospital.beds for update to authenticated
using(core.has_org_permission(organization_id,'hospital.beds.manage') and core.has_facility_department_access(organization_id,facility_id,department_id))
with check(core.has_org_permission(organization_id,'hospital.beds.manage') and core.has_facility_department_access(organization_id,facility_id,department_id));
create policy inpatient_beds_delete on hospital.beds for delete to authenticated
using(core.has_org_permission(organization_id,'hospital.beds.manage') and core.has_facility_department_access(organization_id,facility_id,department_id));

create index wards_department_scope_fk_idx on hospital.wards(department_id,organization_id);
create index rooms_ward_scope_fk_idx on hospital.rooms(ward_id,organization_id,facility_id,department_id);
create index beds_ward_scope_fk_idx on hospital.beds(ward_id,organization_id,facility_id,department_id);
create index beds_room_scope_fk_idx on hospital.beds(room_id,organization_id,facility_id,department_id,ward_id);
create index inpatient_facility_scope_fk_idx on hospital.inpatient_admissions(facility_id,organization_id);
create index inpatient_department_scope_fk_idx on hospital.inpatient_admissions(department_id,organization_id);
create index inpatient_patient_scope_fk_idx on hospital.inpatient_admissions(patient_id,organization_id);
create index inpatient_encounter_scope_fk_idx on hospital.inpatient_admissions(encounter_id,organization_id) where encounter_id is not null;
create index inpatient_professional_scope_fk_idx on hospital.inpatient_admissions(attending_professional_id,organization_id) where attending_professional_id is not null;
create index inpatient_current_bed_scope_fk_idx on hospital.inpatient_admissions(current_bed_id,organization_id,facility_id,department_id,current_ward_id) where current_bed_id is not null;
create index inpatient_movement_admission_scope_fk_idx on hospital.inpatient_bed_movements(admission_id,organization_id);
create index inpatient_movement_from_bed_scope_fk_idx on hospital.inpatient_bed_movements(from_bed_id,organization_id,facility_id,department_id,from_ward_id) where from_bed_id is not null;
create index inpatient_movement_to_bed_scope_fk_idx on hospital.inpatient_bed_movements(to_bed_id,organization_id,facility_id,department_id,to_ward_id) where to_bed_id is not null;
create index inpatient_event_admission_scope_fk_idx on hospital.inpatient_events(admission_id,organization_id);

create or replace function hospital.set_bed_operational_status(
 p_organization_id uuid,
 p_bed_id uuid,
 p_new_status text,
 p_notes text default null
) returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
 v_facility_id uuid;
 v_department_id uuid;
 v_current_status text;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if p_new_status not in ('available','reserved','cleaning','maintenance','out_of_service') then
   raise exception 'Invalid operational bed status';
 end if;
 select facility_id,department_id,status into v_facility_id,v_department_id,v_current_status
 from hospital.beds where id=p_bed_id and organization_id=p_organization_id for update;
 if not found then raise exception 'Bed not found'; end if;
 if not core.has_org_permission(p_organization_id,'hospital.beds.manage')
    or not core.has_facility_department_access(p_organization_id,v_facility_id,v_department_id) then
   raise exception 'Insufficient permission to manage bed status';
 end if;
 if exists(select 1 from hospital.inpatient_admissions a
           where a.organization_id=p_organization_id and a.current_bed_id=p_bed_id and a.status='admitted') then
   raise exception 'Bed is assigned to an active inpatient admission';
 end if;
 perform set_config('hospital.internal_bed_state_change','on',true);
 update hospital.beds set status=p_new_status,notes=coalesce(nullif(btrim(p_notes),''),notes),updated_at=now()
 where id=p_bed_id and organization_id=p_organization_id;
end;
$$;
revoke all on function hospital.set_bed_operational_status(uuid,uuid,text,text) from public,anon;
grant execute on function hospital.set_bed_operational_status(uuid,uuid,text,text) to authenticated;
