
begin;
create schema if not exists clinical;
create unique index if not exists hospital_professionals_id_org_uq on hospital.professionals(id,organization_id);

insert into core.permissions(permission_code,description,domain) values
('clinical.read','Consultar episódios e dados clínicos autorizados','clinical'),
('clinical.write','Registar e actualizar dados clínicos autorizados','clinical'),
('clinical.notes.read','Consultar notas clínicas','clinical'),
('clinical.notes.write','Criar e corrigir notas clínicas em rascunho','clinical'),
('clinical.scope.override','Acesso clínico institucional fora do âmbito atribuído','clinical'),
('clinical.supervise','Supervisionar processos clínicos','clinical')
on conflict(permission_code) do nothing;

insert into core.role_permissions(role_id,permission_id)
select r.id,p.id from core.roles r
join core.permissions p on p.permission_code = any(array_remove(array[
 case when r.role_key in ('physician','nurse','psychologist','hospital_admin','group_owner') then 'clinical.read' end,
 case when r.role_key in ('physician','nurse','psychologist','hospital_admin','group_owner') then 'clinical.write' end,
 case when r.role_key in ('physician','psychologist','hospital_admin','group_owner') then 'clinical.notes.read' end,
 case when r.role_key in ('physician','psychologist','hospital_admin','group_owner') then 'clinical.notes.write' end,
 case when r.role_key in ('hospital_admin','group_owner') then 'clinical.scope.override' end,
 case when r.role_key in ('hospital_admin','group_owner') then 'clinical.supervise' end
],null))
on conflict(role_id,permission_id) do nothing;

create table if not exists clinical.encounters(
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null references core.organizations(id) on delete restrict,
 facility_id uuid not null, department_id uuid not null, patient_id uuid not null,
 attending_professional_id uuid, encounter_number text not null,
 encounter_type text not null default 'consultation' check(encounter_type in ('consultation','emergency','inpatient','outpatient','follow_up','procedure','other')),
 status text not null default 'open' check(status in ('open','in_progress','on_hold','closed','cancelled')),
 opened_at timestamptz not null default now(), closed_at timestamptz, chief_complaint text,
 created_by uuid references auth.users(id) on delete set null,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 constraint encounters_closed_after_open check(closed_at is null or closed_at>=opened_at),
 constraint encounters_id_org_uk unique(id,organization_id),
 constraint encounters_org_number_uk unique(organization_id,encounter_number),
 constraint encounters_facility_org_fk foreign key(facility_id,organization_id) references core.facilities(id,organization_id) on delete restrict,
 constraint encounters_department_org_fk foreign key(department_id,organization_id) references core.departments(id,organization_id) on delete restrict,
 constraint encounters_patient_org_fk foreign key(patient_id,organization_id) references patient.records(id,organization_id) on delete restrict,
 constraint encounters_professional_org_fk foreign key(attending_professional_id,organization_id) references hospital.professionals(id,organization_id) on delete restrict
);

create table if not exists clinical.diagnoses(
 id uuid primary key default gen_random_uuid(), organization_id uuid not null references core.organizations(id) on delete restrict,
 encounter_id uuid not null, patient_id uuid not null, diagnosed_by_professional_id uuid,
 code_system text, diagnosis_code text, description text not null,
 diagnosis_type text not null default 'clinical' check(diagnosis_type in ('clinical','differential','working','final','comorbidity')),
 clinical_status text not null default 'active' check(clinical_status in ('active','resolved','inactive','ruled_out')),
 is_primary boolean not null default false, diagnosed_at timestamptz not null default now(),
 created_by uuid references auth.users(id) on delete set null, created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 constraint diagnoses_encounter_org_fk foreign key(encounter_id,organization_id) references clinical.encounters(id,organization_id) on delete restrict,
 constraint diagnoses_patient_org_fk foreign key(patient_id,organization_id) references patient.records(id,organization_id) on delete restrict,
 constraint diagnoses_professional_org_fk foreign key(diagnosed_by_professional_id,organization_id) references hospital.professionals(id,organization_id) on delete restrict
);

create table if not exists clinical.observations(
 id uuid primary key default gen_random_uuid(), organization_id uuid not null references core.organizations(id) on delete restrict,
 encounter_id uuid not null, patient_id uuid not null, measured_by_professional_id uuid,
 observation_code text not null, observation_label text not null, value_numeric numeric(14,4), value_text text, unit text,
 reference_range jsonb not null default '{}'::jsonb, measured_at timestamptz not null default now(), notes text,
 created_by uuid references auth.users(id) on delete set null, created_at timestamptz not null default now(),
 constraint observations_value_present check(value_numeric is not null or nullif(btrim(value_text),'') is not null),
 constraint observations_encounter_org_fk foreign key(encounter_id,organization_id) references clinical.encounters(id,organization_id) on delete restrict,
 constraint observations_patient_org_fk foreign key(patient_id,organization_id) references patient.records(id,organization_id) on delete restrict,
 constraint observations_professional_org_fk foreign key(measured_by_professional_id,organization_id) references hospital.professionals(id,organization_id) on delete restrict
);

create table if not exists clinical.clinical_notes(
 id uuid primary key default gen_random_uuid(), organization_id uuid not null references core.organizations(id) on delete restrict,
 encounter_id uuid not null, patient_id uuid not null, author_professional_id uuid,
 note_type text not null default 'progress' check(note_type in ('initial','progress','consultation','discharge','procedure','handover','other')),
 note_body text not null check(length(btrim(note_body))>0), status text not null default 'draft' check(status in ('draft','signed')),
 signed_at timestamptz, amends_note_id uuid, created_by uuid references auth.users(id) on delete set null,
 created_at timestamptz not null default now(),
 constraint clinical_notes_signed_consistency check((status='draft' and signed_at is null) or (status='signed' and signed_at is not null)),
 constraint clinical_notes_id_org_uk unique(id,organization_id),
 constraint clinical_notes_encounter_org_fk foreign key(encounter_id,organization_id) references clinical.encounters(id,organization_id) on delete restrict,
 constraint clinical_notes_patient_org_fk foreign key(patient_id,organization_id) references patient.records(id,organization_id) on delete restrict,
 constraint clinical_notes_author_org_fk foreign key(author_professional_id,organization_id) references hospital.professionals(id,organization_id) on delete restrict,
 constraint clinical_notes_amends_org_fk foreign key(amends_note_id,organization_id) references clinical.clinical_notes(id,organization_id) on delete restrict
);

create table if not exists clinical.treatments(
 id uuid primary key default gen_random_uuid(), organization_id uuid not null references core.organizations(id) on delete restrict,
 encounter_id uuid not null, patient_id uuid not null, prescribed_by_professional_id uuid,
 treatment_name text not null, instructions text, route text, dosage text, frequency text,
 start_at timestamptz, end_at timestamptz,
 status text not null default 'planned' check(status in ('planned','active','paused','completed','cancelled')),
 created_by uuid references auth.users(id) on delete set null, created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 constraint treatments_dates_valid check(end_at is null or start_at is null or end_at>=start_at),
 constraint treatments_encounter_org_fk foreign key(encounter_id,organization_id) references clinical.encounters(id,organization_id) on delete restrict,
 constraint treatments_patient_org_fk foreign key(patient_id,organization_id) references patient.records(id,organization_id) on delete restrict,
 constraint treatments_professional_org_fk foreign key(prescribed_by_professional_id,organization_id) references hospital.professionals(id,organization_id) on delete restrict
);

create table if not exists clinical.referrals(
 id uuid primary key default gen_random_uuid(), organization_id uuid not null references core.organizations(id) on delete restrict,
 encounter_id uuid not null, patient_id uuid not null, referred_department_id uuid, referred_to_specialty text,
 referred_by_professional_id uuid, reason text not null,
 urgency text not null default 'routine' check(urgency in ('routine','soon','urgent','emergency')),
 status text not null default 'requested' check(status in ('requested','accepted','declined','completed','cancelled')),
 requested_at timestamptz not null default now(), completed_at timestamptz,
 created_by uuid references auth.users(id) on delete set null, created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 constraint referrals_department_org_fk foreign key(referred_department_id,organization_id) references core.departments(id,organization_id) on delete restrict,
 constraint referrals_encounter_org_fk foreign key(encounter_id,organization_id) references clinical.encounters(id,organization_id) on delete restrict,
 constraint referrals_patient_org_fk foreign key(patient_id,organization_id) references patient.records(id,organization_id) on delete restrict,
 constraint referrals_professional_org_fk foreign key(referred_by_professional_id,organization_id) references hospital.professionals(id,organization_id) on delete restrict
);

create index if not exists clinical_encounters_patient_opened_idx on clinical.encounters(organization_id,patient_id,opened_at desc);
create index if not exists clinical_encounters_scope_status_idx on clinical.encounters(organization_id,facility_id,department_id,status);
create index if not exists clinical_diagnoses_patient_date_idx on clinical.diagnoses(organization_id,patient_id,diagnosed_at desc);
create index if not exists clinical_observations_patient_measured_idx on clinical.observations(organization_id,patient_id,measured_at desc);
create index if not exists clinical_notes_encounter_created_idx on clinical.clinical_notes(organization_id,encounter_id,created_at desc);
create index if not exists clinical_treatments_patient_status_idx on clinical.treatments(organization_id,patient_id,status);
create index if not exists clinical_referrals_patient_status_idx on clinical.referrals(organization_id,patient_id,status);

alter table clinical.encounters enable row level security;
alter table clinical.diagnoses enable row level security;
alter table clinical.observations enable row level security;
alter table clinical.clinical_notes enable row level security;
alter table clinical.treatments enable row level security;
alter table clinical.referrals enable row level security;

create policy clinical_encounters_read on clinical.encounters for select to authenticated
using(core.has_org_permission(organization_id,'clinical.read') and
 (core.has_org_permission(organization_id,'clinical.scope.override') or core.has_facility_department_access(organization_id,facility_id,department_id)));
create policy clinical_encounters_insert on clinical.encounters for insert to authenticated
with check(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override') or core.has_facility_department_access(organization_id,facility_id,department_id)));
create policy clinical_encounters_update on clinical.encounters for update to authenticated
using(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override') or core.has_facility_department_access(organization_id,facility_id,department_id)))
with check(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override') or core.has_facility_department_access(organization_id,facility_id,department_id)));

create policy clinical_diagnoses_read on clinical.diagnoses for select to authenticated
using(core.has_org_permission(organization_id,'clinical.read') and
 (core.has_org_permission(organization_id,'clinical.scope.override') or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));
create policy clinical_diagnoses_insert on clinical.diagnoses for insert to authenticated
with check(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override') or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));
create policy clinical_diagnoses_update on clinical.diagnoses for update to authenticated
using(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override') or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)))
with check(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override') or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));

create policy clinical_observations_read on clinical.observations for select to authenticated
using(core.has_org_permission(organization_id,'clinical.read') and
 (core.has_org_permission(organization_id,'clinical.scope.override') or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));
create policy clinical_observations_insert on clinical.observations for insert to authenticated
with check(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override') or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));
create policy clinical_observations_update on clinical.observations for update to authenticated
using(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override') or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)))
with check(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override') or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));

create policy clinical_notes_read on clinical.clinical_notes for select to authenticated
using(core.has_org_permission(organization_id,'clinical.notes.read') and
 (core.has_org_permission(organization_id,'clinical.scope.override') or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));
create policy clinical_notes_insert on clinical.clinical_notes for insert to authenticated
with check(core.has_org_permission(organization_id,'clinical.notes.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override') or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));
create policy clinical_notes_update_draft on clinical.clinical_notes for update to authenticated
using(status='draft' and core.has_org_permission(organization_id,'clinical.notes.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override') or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)))
with check(status='draft' and core.has_org_permission(organization_id,'clinical.notes.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override') or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));

create policy clinical_treatments_read on clinical.treatments for select to authenticated
using(core.has_org_permission(organization_id,'clinical.read') and
 (core.has_org_permission(organization_id,'clinical.scope.override') or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));
create policy clinical_treatments_insert on clinical.treatments for insert to authenticated
with check(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override') or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));
create policy clinical_treatments_update on clinical.treatments for update to authenticated
using(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override') or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)))
with check(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override') or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));

create policy clinical_referrals_read on clinical.referrals for select to authenticated
using(core.has_org_permission(organization_id,'clinical.read') and
 (core.has_org_permission(organization_id,'clinical.scope.override') or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));
create policy clinical_referrals_insert on clinical.referrals for insert to authenticated
with check(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override') or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));
create policy clinical_referrals_update on clinical.referrals for update to authenticated
using(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override') or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)))
with check(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override') or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));

create or replace function clinical.guard_clinical_note()
returns trigger language plpgsql set search_path=pg_catalog,clinical as $function$
begin
 if tg_op='DELETE' then raise exception 'Clinical notes cannot be deleted; create an amendment instead'; end if;
 if tg_op='UPDATE' then
  if old.status='signed' then raise exception 'Signed clinical notes are immutable; create an amendment instead'; end if;
  new.organization_id:=old.organization_id; new.encounter_id:=old.encounter_id; new.patient_id:=old.patient_id;
  new.author_professional_id:=old.author_professional_id; new.created_by:=old.created_by; new.created_at:=old.created_at;
 end if;
 if new.status='signed' and new.signed_at is null then new.signed_at:=now(); end if;
 return new;
end; $function$;

create trigger clinical_notes_guard before update or delete on clinical.clinical_notes
for each row execute function clinical.guard_clinical_note();

create or replace function clinical.write_audit_event()
returns trigger language plpgsql security definer set search_path=pg_catalog,audit,auth as $function$
declare v_row jsonb; v_org uuid; v_facility uuid; v_id uuid;
begin
 v_row:=to_jsonb(new);
 v_org:=nullif(v_row->>'organization_id','')::uuid;
 v_facility:=nullif(v_row->>'facility_id','')::uuid;
 v_id:=nullif(v_row->>'id','')::uuid;
 insert into audit.audit_events(organization_id,facility_id,actor_user_id,event_type,action,resource_type,resource_id,metadata)
 values(v_org,v_facility,auth.uid(),'clinical',lower(tg_op),tg_table_schema||'.'||tg_table_name,v_id,
 jsonb_build_object('source','database_trigger','table',tg_table_name));
 return new;
end; $function$;
revoke all on function clinical.write_audit_event() from public,anon,authenticated;
revoke all on function clinical.guard_clinical_note() from public,anon,authenticated;

create trigger clinical_encounters_audit after insert or update on clinical.encounters for each row execute function clinical.write_audit_event();
create trigger clinical_diagnoses_audit after insert or update on clinical.diagnoses for each row execute function clinical.write_audit_event();
create trigger clinical_observations_audit after insert on clinical.observations for each row execute function clinical.write_audit_event();
create trigger clinical_notes_audit after insert or update on clinical.clinical_notes for each row execute function clinical.write_audit_event();
create trigger clinical_treatments_audit after insert or update on clinical.treatments for each row execute function clinical.write_audit_event();
create trigger clinical_referrals_audit after insert or update on clinical.referrals for each row execute function clinical.write_audit_event();

create trigger clinical_encounters_updated_at before update on clinical.encounters for each row execute function core.set_updated_at();
create trigger clinical_diagnoses_updated_at before update on clinical.diagnoses for each row execute function core.set_updated_at();
create trigger clinical_treatments_updated_at before update on clinical.treatments for each row execute function core.set_updated_at();
create trigger clinical_referrals_updated_at before update on clinical.referrals for each row execute function core.set_updated_at();

grant usage on schema clinical to authenticated,service_role;
grant select,insert,update on clinical.encounters,clinical.diagnoses,clinical.observations,clinical.clinical_notes,clinical.treatments,clinical.referrals to authenticated;
grant all on clinical.encounters,clinical.diagnoses,clinical.observations,clinical.clinical_notes,clinical.treatments,clinical.referrals to service_role;
commit;
