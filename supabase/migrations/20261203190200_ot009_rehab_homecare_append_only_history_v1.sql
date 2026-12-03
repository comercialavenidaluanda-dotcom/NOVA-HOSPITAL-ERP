-- Append-only audit trail for rehabilitation and home-care records.
create table if not exists hospital.care_workflow_events (
 id uuid primary key default gen_random_uuid(), organization_id uuid not null references core.organizations(id), facility_id uuid not null references core.facilities(id), department_id uuid not null references core.departments(id), service_line text not null check(service_line in ('rehabilitation','home_care')), entity_type text not null check(entity_type in ('plan','session','episode','visit')), record_id uuid not null, parent_id uuid, action text not null check(action in ('INSERT','UPDATE')), previous_values jsonb, new_values jsonb, actor_user_id uuid references auth.users(id), occurred_at timestamptz not null default now()
);
create index if not exists care_workflow_events_scope_idx on hospital.care_workflow_events(organization_id,service_line,occurred_at desc);
create index if not exists care_workflow_events_record_idx on hospital.care_workflow_events(record_id,occurred_at desc);
alter table hospital.care_workflow_events enable row level security;
alter table hospital.care_workflow_events force row level security;
create policy care_workflow_events_read on hospital.care_workflow_events for select to authenticated using (((service_line='rehabilitation' and core.has_org_permission(organization_id,'hospital.rehabilitation.read')) or (service_line='home_care' and core.has_org_permission(organization_id,'hospital.home_care.read'))) and core.has_facility_department_access(organization_id,facility_id,department_id));
grant select on hospital.care_workflow_events to authenticated;
revoke insert,update,delete on hospital.care_workflow_events from anon,authenticated;
create or replace function hospital.capture_care_workflow_event() returns trigger language plpgsql security definer set search_path=pg_catalog,hospital as $$
declare v_new jsonb; v_old jsonb; v_org uuid; v_facility uuid; v_department uuid; v_record uuid; v_parent uuid; v_service text; v_entity text;
begin
 if tg_op='INSERT' then v_new:=to_jsonb(new); v_old:=null; else v_new:=to_jsonb(new); v_old:=to_jsonb(old); end if;
 v_org:=(v_new->>'organization_id')::uuid; v_facility:=(v_new->>'facility_id')::uuid; v_department:=(v_new->>'department_id')::uuid; v_record:=(v_new->>'id')::uuid;
 v_service:=case when tg_table_name in ('rehabilitation_plans','rehabilitation_sessions') then 'rehabilitation' else 'home_care' end;
 v_entity:=case tg_table_name when 'rehabilitation_plans' then 'plan' when 'rehabilitation_sessions' then 'session' when 'home_care_episodes' then 'episode' else 'visit' end;
 v_parent:=case when v_new ? 'plan_id' then (v_new->>'plan_id')::uuid when v_new ? 'episode_id' then (v_new->>'episode_id')::uuid else null end;
 insert into hospital.care_workflow_events(organization_id,facility_id,department_id,service_line,entity_type,record_id,parent_id,action,previous_values,new_values,actor_user_id) values(v_org,v_facility,v_department,v_service,v_entity,v_record,v_parent,tg_op,v_old,v_new,auth.uid());
 return new;
end; $$;
revoke all on function hospital.capture_care_workflow_event() from public,anon,authenticated;
drop trigger if exists trg_rehab_plan_event on hospital.rehabilitation_plans;
create trigger trg_rehab_plan_event after insert or update on hospital.rehabilitation_plans for each row execute function hospital.capture_care_workflow_event();
drop trigger if exists trg_rehab_session_event on hospital.rehabilitation_sessions;
create trigger trg_rehab_session_event after insert or update on hospital.rehabilitation_sessions for each row execute function hospital.capture_care_workflow_event();
drop trigger if exists trg_home_episode_event on hospital.home_care_episodes;
create trigger trg_home_episode_event after insert or update on hospital.home_care_episodes for each row execute function hospital.capture_care_workflow_event();
drop trigger if exists trg_home_visit_event on hospital.home_care_visits;
create trigger trg_home_visit_event after insert or update on hospital.home_care_visits for each row execute function hospital.capture_care_workflow_event();
