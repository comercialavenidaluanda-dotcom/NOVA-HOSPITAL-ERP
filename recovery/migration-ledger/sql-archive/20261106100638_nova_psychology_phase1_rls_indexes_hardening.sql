
drop policy if exists clinics_manage on psychology.clinics;
create policy clinics_insert on psychology.clinics for insert to authenticated
with check (core.has_org_permission(organization_id,'psychology.manage'));
create policy clinics_update on psychology.clinics for update to authenticated
using (core.has_org_permission(organization_id,'psychology.manage'))
with check (core.has_org_permission(organization_id,'psychology.manage'));
create policy clinics_delete on psychology.clinics for delete to authenticated
using (core.has_org_permission(organization_id,'psychology.manage'));

drop policy if exists services_manage on psychology.services;
create policy services_insert on psychology.services for insert to authenticated
with check (core.has_org_permission(organization_id,'psychology.manage'));
create policy services_update on psychology.services for update to authenticated
using (core.has_org_permission(organization_id,'psychology.manage'))
with check (core.has_org_permission(organization_id,'psychology.manage'));
create policy services_delete on psychology.services for delete to authenticated
using (core.has_org_permission(organization_id,'psychology.manage'));

drop policy if exists patients_manage on psychology.patients;
create policy patients_insert on psychology.patients for insert to authenticated
with check (core.has_org_permission(organization_id,'psychology.manage'));
create policy patients_update on psychology.patients for update to authenticated
using (core.has_org_permission(organization_id,'psychology.manage'))
with check (core.has_org_permission(organization_id,'psychology.manage'));
create policy patients_delete on psychology.patients for delete to authenticated
using (core.has_org_permission(organization_id,'psychology.manage'));

drop policy if exists guardians_manage on psychology.guardians;
create policy guardians_insert on psychology.guardians for insert to authenticated
with check (core.has_org_permission(organization_id,'psychology.manage'));
create policy guardians_update on psychology.guardians for update to authenticated
using (core.has_org_permission(organization_id,'psychology.manage'))
with check (core.has_org_permission(organization_id,'psychology.manage'));
create policy guardians_delete on psychology.guardians for delete to authenticated
using (core.has_org_permission(organization_id,'psychology.manage'));

drop policy if exists patient_guardians_manage on psychology.patient_guardians;
create policy patient_guardians_insert on psychology.patient_guardians for insert to authenticated
with check (core.has_org_permission(organization_id,'psychology.manage'));
create policy patient_guardians_update on psychology.patient_guardians for update to authenticated
using (core.has_org_permission(organization_id,'psychology.manage'))
with check (core.has_org_permission(organization_id,'psychology.manage'));
create policy patient_guardians_delete on psychology.patient_guardians for delete to authenticated
using (core.has_org_permission(organization_id,'psychology.manage'));

drop policy if exists consents_manage on psychology.consents;
create policy consents_insert on psychology.consents for insert to authenticated
with check (core.has_org_permission(organization_id,'psychology.manage') or core.has_org_permission(organization_id,'psychology.clinical.write'));
create policy consents_update on psychology.consents for update to authenticated
using (core.has_org_permission(organization_id,'psychology.manage') or core.has_org_permission(organization_id,'psychology.clinical.write'))
with check (core.has_org_permission(organization_id,'psychology.manage') or core.has_org_permission(organization_id,'psychology.clinical.write'));
create policy consents_delete on psychology.consents for delete to authenticated
using (core.has_org_permission(organization_id,'psychology.manage'));

drop policy if exists appointments_manage on psychology.appointments;
create policy appointments_insert on psychology.appointments for insert to authenticated
with check (core.has_org_permission(organization_id,'psychology.manage'));
create policy appointments_update on psychology.appointments for update to authenticated
using (core.has_org_permission(organization_id,'psychology.manage'))
with check (core.has_org_permission(organization_id,'psychology.manage'));
create policy appointments_delete on psychology.appointments for delete to authenticated
using (core.has_org_permission(organization_id,'psychology.manage'));

drop policy if exists assessments_clinical_manage on psychology.assessments;
create policy assessments_clinical_insert on psychology.assessments for insert to authenticated
with check (core.has_org_permission(organization_id,'psychology.clinical.write'));
create policy assessments_clinical_update on psychology.assessments for update to authenticated
using (core.has_org_permission(organization_id,'psychology.clinical.write'))
with check (core.has_org_permission(organization_id,'psychology.clinical.write'));
create policy assessments_clinical_delete on psychology.assessments for delete to authenticated
using (core.has_org_permission(organization_id,'psychology.clinical.write'));

drop policy if exists care_plans_clinical_manage on psychology.care_plans;
create policy care_plans_clinical_insert on psychology.care_plans for insert to authenticated
with check (core.has_org_permission(organization_id,'psychology.clinical.write'));
create policy care_plans_clinical_update on psychology.care_plans for update to authenticated
using (core.has_org_permission(organization_id,'psychology.clinical.write'))
with check (core.has_org_permission(organization_id,'psychology.clinical.write'));
create policy care_plans_clinical_delete on psychology.care_plans for delete to authenticated
using (core.has_org_permission(organization_id,'psychology.clinical.write'));

drop policy if exists sessions_clinical_manage on psychology.sessions;
create policy sessions_clinical_insert on psychology.sessions for insert to authenticated
with check (core.has_org_permission(organization_id,'psychology.clinical.write'));
create policy sessions_clinical_update on psychology.sessions for update to authenticated
using (core.has_org_permission(organization_id,'psychology.clinical.write'))
with check (core.has_org_permission(organization_id,'psychology.clinical.write'));
create policy sessions_clinical_delete on psychology.sessions for delete to authenticated
using (core.has_org_permission(organization_id,'psychology.clinical.write'));

drop policy if exists session_notes_clinical_manage on psychology.session_notes;
create policy session_notes_clinical_insert on psychology.session_notes for insert to authenticated
with check (core.has_org_permission(organization_id,'psychology.clinical.write'));
create policy session_notes_clinical_update on psychology.session_notes for update to authenticated
using (core.has_org_permission(organization_id,'psychology.clinical.write'))
with check (core.has_org_permission(organization_id,'psychology.clinical.write'));
create policy session_notes_clinical_delete on psychology.session_notes for delete to authenticated
using (core.has_org_permission(organization_id,'psychology.clinical.write'));

create index if not exists psychology_clinics_facility_org_fk_idx on psychology.clinics(facility_id, organization_id);
create index if not exists psychology_clinics_department_org_fk_idx on psychology.clinics(department_id, organization_id);
create index if not exists psychology_clinics_created_by_fk_idx on psychology.clinics(created_by);
create index if not exists psychology_services_clinic_org_fk_idx on psychology.services(clinic_id, organization_id);
create index if not exists psychology_services_created_by_fk_idx on psychology.services(created_by);
create index if not exists psychology_patients_clinic_org_fk_idx on psychology.patients(clinic_id, organization_id);
create index if not exists psychology_patients_created_by_fk_idx on psychology.patients(created_by);
create index if not exists psychology_guardians_user_fk_idx on psychology.guardians(user_id);
create index if not exists psychology_patient_guardians_patient_org_fk_idx on psychology.patient_guardians(patient_id, organization_id);
create index if not exists psychology_patient_guardians_guardian_org_fk_idx on psychology.patient_guardians(guardian_id, organization_id);
create index if not exists psychology_consents_patient_org_fk_idx on psychology.consents(patient_id, organization_id);
create index if not exists psychology_consents_guardian_org_fk_idx on psychology.consents(guardian_id, organization_id);
create index if not exists psychology_consents_recorded_by_fk_idx on psychology.consents(recorded_by);
create index if not exists psychology_appointments_clinic_org_fk_idx on psychology.appointments(clinic_id, organization_id);
create index if not exists psychology_appointments_patient_org_fk_idx on psychology.appointments(patient_id, organization_id);
create index if not exists psychology_appointments_service_org_fk_idx on psychology.appointments(service_id, organization_id);
create index if not exists psychology_appointments_facility_org_fk_idx on psychology.appointments(facility_id, organization_id);
create index if not exists psychology_appointments_department_org_fk_idx on psychology.appointments(department_id, organization_id);
create index if not exists psychology_appointments_created_by_fk_idx on psychology.appointments(created_by);
create index if not exists psychology_assessments_patient_org_fk_idx on psychology.assessments(patient_id, organization_id);
create index if not exists psychology_assessments_clinic_org_fk_idx on psychology.assessments(clinic_id, organization_id);
create index if not exists psychology_assessments_created_by_fk_idx on psychology.assessments(created_by);
create index if not exists psychology_care_plans_patient_org_fk_idx on psychology.care_plans(patient_id, organization_id);
create index if not exists psychology_care_plans_clinic_org_fk_idx on psychology.care_plans(clinic_id, organization_id);
create index if not exists psychology_care_plans_created_by_fk_idx on psychology.care_plans(created_by);
create index if not exists psychology_sessions_appointment_org_fk_idx on psychology.sessions(appointment_id, organization_id);
create index if not exists psychology_sessions_patient_org_fk_idx on psychology.sessions(patient_id, organization_id);
create index if not exists psychology_sessions_clinic_org_fk_idx on psychology.sessions(clinic_id, organization_id);
create index if not exists psychology_sessions_care_plan_org_fk_idx on psychology.sessions(care_plan_id, organization_id);
create index if not exists psychology_sessions_created_by_fk_idx on psychology.sessions(created_by);
create index if not exists psychology_session_notes_session_org_fk_idx on psychology.session_notes(session_id, organization_id);
create index if not exists psychology_session_notes_patient_org_fk_idx on psychology.session_notes(patient_id, organization_id);
create index if not exists psychology_session_notes_created_by_fk_idx on psychology.session_notes(created_by);
