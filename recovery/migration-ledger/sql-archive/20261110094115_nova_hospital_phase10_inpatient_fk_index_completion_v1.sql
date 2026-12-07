
create index wards_facility_scope_fk_idx on hospital.wards(facility_id,organization_id);
create index wards_created_by_fk_idx on hospital.wards(created_by) where created_by is not null;
create index rooms_created_by_fk_idx on hospital.rooms(created_by) where created_by is not null;
create index beds_created_by_fk_idx on hospital.beds(created_by) where created_by is not null;
create index inpatient_admissions_admitted_by_fk_idx on hospital.inpatient_admissions(admitted_by) where admitted_by is not null;
create index inpatient_admissions_discharged_by_fk_idx on hospital.inpatient_admissions(discharged_by) where discharged_by is not null;
create index inpatient_movements_moved_by_fk_idx on hospital.inpatient_bed_movements(moved_by) where moved_by is not null;
create index inpatient_events_actor_user_fk_idx on hospital.inpatient_events(actor_user_id) where actor_user_id is not null;
