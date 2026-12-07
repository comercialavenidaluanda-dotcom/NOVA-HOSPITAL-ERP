
create policy specialties_read on psychology.specialties for select to authenticated using(status='active');

create policy professionals_read on psychology.professionals for select to authenticated
using(user_id=auth.uid() or core.has_org_permission(organization_id,'psychology.team.read') or core.has_org_permission(organization_id,'psychology.team.manage'));
create policy professionals_insert on psychology.professionals for insert to authenticated
with check(core.has_org_permission(organization_id,'psychology.team.manage'));
create policy professionals_update on psychology.professionals for update to authenticated
using(core.has_org_permission(organization_id,'psychology.team.manage'))
with check(core.has_org_permission(organization_id,'psychology.team.manage'));
create policy professionals_delete on psychology.professionals for delete to authenticated
using(core.has_org_permission(organization_id,'psychology.team.manage'));

create policy professional_clinics_read on psychology.professional_clinics for select to authenticated
using(core.has_org_permission(organization_id,'psychology.team.read') or core.has_org_permission(organization_id,'psychology.team.manage'));
create policy professional_clinics_insert on psychology.professional_clinics for insert to authenticated
with check(core.has_org_permission(organization_id,'psychology.team.manage'));
create policy professional_clinics_update on psychology.professional_clinics for update to authenticated
using(core.has_org_permission(organization_id,'psychology.team.manage'))
with check(core.has_org_permission(organization_id,'psychology.team.manage'));
create policy professional_clinics_delete on psychology.professional_clinics for delete to authenticated
using(core.has_org_permission(organization_id,'psychology.team.manage'));

create policy professional_services_read on psychology.professional_services for select to authenticated
using(core.has_org_permission(organization_id,'psychology.team.read') or core.has_org_permission(organization_id,'psychology.team.manage'));
create policy professional_services_insert on psychology.professional_services for insert to authenticated
with check(core.has_org_permission(organization_id,'psychology.team.manage'));
create policy professional_services_update on psychology.professional_services for update to authenticated
using(core.has_org_permission(organization_id,'psychology.team.manage'))
with check(core.has_org_permission(organization_id,'psychology.team.manage'));
create policy professional_services_delete on psychology.professional_services for delete to authenticated
using(core.has_org_permission(organization_id,'psychology.team.manage'));

create policy patient_care_team_read on psychology.patient_care_team for select to authenticated
using(core.has_org_permission(organization_id,'psychology.team.manage') or psychology.can_access_patient(organization_id,patient_id));
create policy patient_care_team_insert on psychology.patient_care_team for insert to authenticated
with check(core.has_org_permission(organization_id,'psychology.team.manage'));
create policy patient_care_team_update on psychology.patient_care_team for update to authenticated
using(core.has_org_permission(organization_id,'psychology.team.manage'))
with check(core.has_org_permission(organization_id,'psychology.team.manage'));
create policy patient_care_team_delete on psychology.patient_care_team for delete to authenticated
using(core.has_org_permission(organization_id,'psychology.team.manage'));

drop policy if exists patients_read on psychology.patients;
drop policy if exists patients_insert on psychology.patients;
drop policy if exists patients_update on psychology.patients;
drop policy if exists patients_delete on psychology.patients;
create policy patients_read on psychology.patients for select to authenticated
using(core.has_org_permission(organization_id,'psychology.manage') or psychology.can_access_patient(organization_id,id));
create policy patients_insert on psychology.patients for insert to authenticated
with check(core.has_org_permission(organization_id,'psychology.manage') or core.has_org_permission(organization_id,'psychology.patients.register'));
create policy patients_update on psychology.patients for update to authenticated
using(core.has_org_permission(organization_id,'psychology.manage'))
with check(core.has_org_permission(organization_id,'psychology.manage'));
create policy patients_delete on psychology.patients for delete to authenticated
using(core.has_org_permission(organization_id,'psychology.manage'));

drop policy if exists guardians_read on psychology.guardians;
drop policy if exists guardians_insert on psychology.guardians;
drop policy if exists guardians_update on psychology.guardians;
drop policy if exists guardians_delete on psychology.guardians;
create policy guardians_read on psychology.guardians for select to authenticated
using(core.has_org_permission(organization_id,'psychology.manage') or exists(
 select 1 from psychology.patient_guardians pg
 where pg.guardian_id=guardians.id and psychology.can_access_patient(pg.organization_id,pg.patient_id)
));
create policy guardians_insert on psychology.guardians for insert to authenticated
with check(core.has_org_permission(organization_id,'psychology.manage') or core.has_org_permission(organization_id,'psychology.patients.register'));
create policy guardians_update on psychology.guardians for update to authenticated
using(core.has_org_permission(organization_id,'psychology.manage'))
with check(core.has_org_permission(organization_id,'psychology.manage'));
create policy guardians_delete on psychology.guardians for delete to authenticated
using(core.has_org_permission(organization_id,'psychology.manage'));

drop policy if exists patient_guardians_read on psychology.patient_guardians;
drop policy if exists patient_guardians_insert on psychology.patient_guardians;
drop policy if exists patient_guardians_update on psychology.patient_guardians;
drop policy if exists patient_guardians_delete on psychology.patient_guardians;
create policy patient_guardians_read on psychology.patient_guardians for select to authenticated
using(core.has_org_permission(organization_id,'psychology.manage') or psychology.can_access_patient(organization_id,patient_id));
create policy patient_guardians_insert on psychology.patient_guardians for insert to authenticated
with check(core.has_org_permission(organization_id,'psychology.manage') or core.has_org_permission(organization_id,'psychology.patients.register'));
create policy patient_guardians_update on psychology.patient_guardians for update to authenticated
using(core.has_org_permission(organization_id,'psychology.manage'))
with check(core.has_org_permission(organization_id,'psychology.manage'));
create policy patient_guardians_delete on psychology.patient_guardians for delete to authenticated
using(core.has_org_permission(organization_id,'psychology.manage'));

drop policy if exists consents_clinical_read on psychology.consents;
drop policy if exists consents_insert on psychology.consents;
drop policy if exists consents_update on psychology.consents;
drop policy if exists consents_delete on psychology.consents;
create policy consents_clinical_read on psychology.consents for select to authenticated
using(core.has_org_permission(organization_id,'psychology.manage') or psychology.can_access_patient(organization_id,patient_id));
create policy consents_insert on psychology.consents for insert to authenticated
with check(core.has_org_permission(organization_id,'psychology.manage') or (core.has_org_permission(organization_id,'psychology.clinical.write') and psychology.can_access_patient(organization_id,patient_id)) or core.has_org_permission(organization_id,'psychology.patients.register'));
create policy consents_update on psychology.consents for update to authenticated
using(core.has_org_permission(organization_id,'psychology.manage') or (core.has_org_permission(organization_id,'psychology.clinical.write') and psychology.can_access_patient(organization_id,patient_id)))
with check(core.has_org_permission(organization_id,'psychology.manage') or (core.has_org_permission(organization_id,'psychology.clinical.write') and psychology.can_access_patient(organization_id,patient_id)));
create policy consents_delete on psychology.consents for delete to authenticated
using(core.has_org_permission(organization_id,'psychology.manage'));

drop policy if exists appointments_read on psychology.appointments;
drop policy if exists appointments_insert on psychology.appointments;
drop policy if exists appointments_update on psychology.appointments;
drop policy if exists appointments_delete on psychology.appointments;
create policy appointments_read on psychology.appointments for select to authenticated
using(core.has_org_permission(organization_id,'psychology.schedule.manage') or (core.has_org_permission(organization_id,'psychology.schedule.read') and psychology.can_access_patient(organization_id,patient_id)));
create policy appointments_insert on psychology.appointments for insert to authenticated
with check(core.has_org_permission(organization_id,'psychology.schedule.manage'));
create policy appointments_update on psychology.appointments for update to authenticated
using(core.has_org_permission(organization_id,'psychology.schedule.manage'))
with check(core.has_org_permission(organization_id,'psychology.schedule.manage'));
create policy appointments_delete on psychology.appointments for delete to authenticated
using(core.has_org_permission(organization_id,'psychology.schedule.manage'));

drop policy if exists assessments_clinical_read on psychology.assessments;
drop policy if exists assessments_clinical_insert on psychology.assessments;
drop policy if exists assessments_clinical_update on psychology.assessments;
drop policy if exists assessments_clinical_delete on psychology.assessments;
create policy assessments_clinical_read on psychology.assessments for select to authenticated
using(core.has_org_permission(organization_id,'psychology.clinical.supervise') or (core.has_org_permission(organization_id,'psychology.clinical.read') and psychology.can_access_patient(organization_id,patient_id)));
create policy assessments_clinical_insert on psychology.assessments for insert to authenticated
with check(core.has_org_permission(organization_id,'psychology.clinical.write') and psychology.can_access_patient(organization_id,patient_id));
create policy assessments_clinical_update on psychology.assessments for update to authenticated
using(core.has_org_permission(organization_id,'psychology.clinical.write') and psychology.can_access_patient(organization_id,patient_id))
with check(core.has_org_permission(organization_id,'psychology.clinical.write') and psychology.can_access_patient(organization_id,patient_id));
create policy assessments_clinical_delete on psychology.assessments for delete to authenticated
using(core.has_org_permission(organization_id,'psychology.clinical.supervise'));

drop policy if exists care_plans_clinical_read on psychology.care_plans;
drop policy if exists care_plans_clinical_insert on psychology.care_plans;
drop policy if exists care_plans_clinical_update on psychology.care_plans;
drop policy if exists care_plans_clinical_delete on psychology.care_plans;
create policy care_plans_clinical_read on psychology.care_plans for select to authenticated
using(core.has_org_permission(organization_id,'psychology.clinical.supervise') or (core.has_org_permission(organization_id,'psychology.clinical.read') and psychology.can_access_patient(organization_id,patient_id)));
create policy care_plans_clinical_insert on psychology.care_plans for insert to authenticated
with check(core.has_org_permission(organization_id,'psychology.clinical.write') and psychology.can_access_patient(organization_id,patient_id));
create policy care_plans_clinical_update on psychology.care_plans for update to authenticated
using(core.has_org_permission(organization_id,'psychology.clinical.write') and psychology.can_access_patient(organization_id,patient_id))
with check(core.has_org_permission(organization_id,'psychology.clinical.write') and psychology.can_access_patient(organization_id,patient_id));
create policy care_plans_clinical_delete on psychology.care_plans for delete to authenticated
using(core.has_org_permission(organization_id,'psychology.clinical.supervise'));

drop policy if exists sessions_clinical_read on psychology.sessions;
drop policy if exists sessions_clinical_insert on psychology.sessions;
drop policy if exists sessions_clinical_update on psychology.sessions;
drop policy if exists sessions_clinical_delete on psychology.sessions;
create policy sessions_clinical_read on psychology.sessions for select to authenticated
using(core.has_org_permission(organization_id,'psychology.clinical.supervise') or (core.has_org_permission(organization_id,'psychology.clinical.read') and psychology.can_access_patient(organization_id,patient_id)));
create policy sessions_clinical_insert on psychology.sessions for insert to authenticated
with check(core.has_org_permission(organization_id,'psychology.clinical.write') and psychology.can_access_patient(organization_id,patient_id));
create policy sessions_clinical_update on psychology.sessions for update to authenticated
using(core.has_org_permission(organization_id,'psychology.clinical.write') and psychology.can_access_patient(organization_id,patient_id))
with check(core.has_org_permission(organization_id,'psychology.clinical.write') and psychology.can_access_patient(organization_id,patient_id));
create policy sessions_clinical_delete on psychology.sessions for delete to authenticated
using(core.has_org_permission(organization_id,'psychology.clinical.supervise'));

drop policy if exists session_notes_clinical_read on psychology.session_notes;
drop policy if exists session_notes_clinical_insert on psychology.session_notes;
drop policy if exists session_notes_clinical_update on psychology.session_notes;
drop policy if exists session_notes_clinical_delete on psychology.session_notes;
create policy session_notes_clinical_read on psychology.session_notes for select to authenticated
using(core.has_org_permission(organization_id,'psychology.clinical.supervise') or (
 core.has_org_permission(organization_id,'psychology.clinical.read')
 and psychology.can_access_patient(organization_id,patient_id)
 and (confidentiality_level='clinical_team' or exists(select 1 from psychology.professionals pr where pr.id=author_professional_id and pr.user_id=auth.uid()))
));
create policy session_notes_clinical_insert on psychology.session_notes for insert to authenticated
with check(core.has_org_permission(organization_id,'psychology.clinical.write') and psychology.can_access_patient(organization_id,patient_id));
create policy session_notes_clinical_update on psychology.session_notes for update to authenticated
using(core.has_org_permission(organization_id,'psychology.clinical.supervise') or (
 core.has_org_permission(organization_id,'psychology.clinical.write') and psychology.can_access_patient(organization_id,patient_id)
 and exists(select 1 from psychology.professionals pr where pr.id=author_professional_id and pr.user_id=auth.uid())
))
with check(core.has_org_permission(organization_id,'psychology.clinical.supervise') or (
 core.has_org_permission(organization_id,'psychology.clinical.write') and psychology.can_access_patient(organization_id,patient_id)
 and exists(select 1 from psychology.professionals pr where pr.id=author_professional_id and pr.user_id=auth.uid())
));
create policy session_notes_clinical_delete on psychology.session_notes for delete to authenticated
using(core.has_org_permission(organization_id,'psychology.clinical.supervise'));

grant usage on schema psychology to authenticated;
grant select,insert,update,delete on all tables in schema psychology to authenticated;
