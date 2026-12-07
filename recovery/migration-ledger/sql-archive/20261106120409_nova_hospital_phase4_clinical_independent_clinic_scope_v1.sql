
begin;

-- Independent Psychology clinics do not have a hospital facility/department.
-- Encounters may therefore be scoped either to a hospital unit or to a Psychology clinic.
alter table clinical.encounters
  add column if not exists clinic_id uuid;

alter table clinical.encounters
  alter column facility_id drop not null,
  alter column department_id drop not null;

create unique index if not exists psychology_clinics_scope_uq
  on psychology.clinics(id,organization_id,facility_id,department_id);

do $$
begin
  if not exists (select 1 from pg_constraint where conrelid='clinical.encounters'::regclass and conname='encounters_clinic_org_fk') then
    alter table clinical.encounters
      add constraint encounters_clinic_org_fk
      foreign key (clinic_id,organization_id)
      references psychology.clinics(id,organization_id)
      on delete restrict;
  end if;
  if not exists (select 1 from pg_constraint where conrelid='clinical.encounters'::regclass and conname='encounters_clinic_scope_fk') then
    alter table clinical.encounters
      add constraint encounters_clinic_scope_fk
      foreign key (clinic_id,organization_id,facility_id,department_id)
      references psychology.clinics(id,organization_id,facility_id,department_id)
      on delete restrict;
  end if;
  if not exists (select 1 from pg_constraint where conrelid='clinical.encounters'::regclass and conname='encounters_valid_scope_ck') then
    alter table clinical.encounters
      add constraint encounters_valid_scope_ck
      check (
        (facility_id is null and department_id is null and clinic_id is not null)
        or
        (facility_id is not null and department_id is not null)
      );
  end if;
end $$;

-- Require an active organization membership for patient-team based access.
create or replace function psychology.can_access_patient(p_organization_id uuid,p_patient_id uuid)
returns boolean
language sql
stable
security definer
set search_path=pg_catalog,psychology,core
as $function$
 select auth.uid() is not null
 and exists (
   select 1 from core.organization_memberships m
   where m.organization_id=p_organization_id
     and m.user_id=auth.uid()
     and m.membership_status='active'
 )
 and (
   core.has_org_permission(p_organization_id,'psychology.clinical.supervise')
   or exists (
     select 1
     from psychology.patient_care_team t
     join psychology.professionals pr
       on pr.id=t.professional_id and pr.organization_id=t.organization_id
     where t.organization_id=p_organization_id
       and t.patient_id=p_patient_id
       and t.status='active'
       and (t.assigned_until is null or t.assigned_until>=current_date)
       and pr.user_id=auth.uid()
       and pr.status='active'
   )
 );
$function$;

revoke all on function psychology.can_access_patient(uuid,uuid) from public,anon;
grant execute on function psychology.can_access_patient(uuid,uuid) to authenticated,service_role;

drop policy if exists clinical_encounters_read on clinical.encounters;
drop policy if exists clinical_encounters_insert on clinical.encounters;
drop policy if exists clinical_encounters_update on clinical.encounters;
create policy clinical_encounters_read on clinical.encounters for select to authenticated
using(core.has_org_permission(organization_id,'clinical.read') and
 (core.has_org_permission(organization_id,'clinical.scope.override')
  or core.has_facility_department_access(organization_id,facility_id,department_id)
  or psychology.can_access_patient(organization_id,patient_id)));
create policy clinical_encounters_insert on clinical.encounters for insert to authenticated
with check(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override')
  or core.has_facility_department_access(organization_id,facility_id,department_id)
  or psychology.can_access_patient(organization_id,patient_id)));
create policy clinical_encounters_update on clinical.encounters for update to authenticated
using(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override')
  or core.has_facility_department_access(organization_id,facility_id,department_id)
  or psychology.can_access_patient(organization_id,patient_id)))
with check(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override')
  or core.has_facility_department_access(organization_id,facility_id,department_id)
  or psychology.can_access_patient(organization_id,patient_id)));

drop policy if exists clinical_diagnoses_read on clinical.diagnoses;
drop policy if exists clinical_diagnoses_insert on clinical.diagnoses;
drop policy if exists clinical_diagnoses_update on clinical.diagnoses;
create policy clinical_diagnoses_read on clinical.diagnoses for select to authenticated
using(core.has_org_permission(organization_id,'clinical.read') and
 (core.has_org_permission(organization_id,'clinical.scope.override')
  or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));
create policy clinical_diagnoses_insert on clinical.diagnoses for insert to authenticated
with check(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override')
  or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));
create policy clinical_diagnoses_update on clinical.diagnoses for update to authenticated
using(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override')
  or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)))
with check(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override')
  or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));

drop policy if exists clinical_observations_read on clinical.observations;
drop policy if exists clinical_observations_insert on clinical.observations;
drop policy if exists clinical_observations_update on clinical.observations;
create policy clinical_observations_read on clinical.observations for select to authenticated
using(core.has_org_permission(organization_id,'clinical.read') and
 (core.has_org_permission(organization_id,'clinical.scope.override')
  or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));
create policy clinical_observations_insert on clinical.observations for insert to authenticated
with check(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override')
  or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));
create policy clinical_observations_update on clinical.observations for update to authenticated
using(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override')
  or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)))
with check(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override')
  or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));

drop policy if exists clinical_notes_read on clinical.clinical_notes;
drop policy if exists clinical_notes_insert on clinical.clinical_notes;
drop policy if exists clinical_notes_update_draft on clinical.clinical_notes;
create policy clinical_notes_read on clinical.clinical_notes for select to authenticated
using(core.has_org_permission(organization_id,'clinical.notes.read') and
 (core.has_org_permission(organization_id,'clinical.scope.override')
  or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));
create policy clinical_notes_insert on clinical.clinical_notes for insert to authenticated
with check(core.has_org_permission(organization_id,'clinical.notes.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override')
  or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));
create policy clinical_notes_update_draft on clinical.clinical_notes for update to authenticated
using(status='draft' and core.has_org_permission(organization_id,'clinical.notes.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override')
  or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)))
with check(status='draft' and core.has_org_permission(organization_id,'clinical.notes.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override')
  or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));

drop policy if exists clinical_treatments_read on clinical.treatments;
drop policy if exists clinical_treatments_insert on clinical.treatments;
drop policy if exists clinical_treatments_update on clinical.treatments;
create policy clinical_treatments_read on clinical.treatments for select to authenticated
using(core.has_org_permission(organization_id,'clinical.read') and
 (core.has_org_permission(organization_id,'clinical.scope.override')
  or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));
create policy clinical_treatments_insert on clinical.treatments for insert to authenticated
with check(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override')
  or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));
create policy clinical_treatments_update on clinical.treatments for update to authenticated
using(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override')
  or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)))
with check(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override')
  or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));

drop policy if exists clinical_referrals_read on clinical.referrals;
drop policy if exists clinical_referrals_insert on clinical.referrals;
drop policy if exists clinical_referrals_update on clinical.referrals;
create policy clinical_referrals_read on clinical.referrals for select to authenticated
using(core.has_org_permission(organization_id,'clinical.read') and
 (core.has_org_permission(organization_id,'clinical.scope.override')
  or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));
create policy clinical_referrals_insert on clinical.referrals for insert to authenticated
with check(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override')
  or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));
create policy clinical_referrals_update on clinical.referrals for update to authenticated
using(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override')
  or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)))
with check(core.has_org_permission(organization_id,'clinical.write') and
 (core.has_org_permission(organization_id,'clinical.scope.override')
  or exists(select 1 from clinical.encounters e where e.id=encounter_id and e.organization_id=organization_id)));

commit;
