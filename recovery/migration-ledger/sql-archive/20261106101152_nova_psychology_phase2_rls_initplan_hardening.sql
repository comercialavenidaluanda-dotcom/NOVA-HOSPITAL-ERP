
drop policy if exists professionals_read on psychology.professionals;
create policy professionals_read on psychology.professionals for select to authenticated
using(user_id=(select auth.uid()) or core.has_org_permission(organization_id,'psychology.team.read') or core.has_org_permission(organization_id,'psychology.team.manage'));

drop policy if exists session_notes_clinical_read on psychology.session_notes;
create policy session_notes_clinical_read on psychology.session_notes for select to authenticated
using(core.has_org_permission(organization_id,'psychology.clinical.supervise') or (
 core.has_org_permission(organization_id,'psychology.clinical.read')
 and psychology.can_access_patient(organization_id,patient_id)
 and (confidentiality_level='clinical_team' or exists(select 1 from psychology.professionals pr where pr.id=author_professional_id and pr.user_id=(select auth.uid())))
));

drop policy if exists session_notes_clinical_update on psychology.session_notes;
create policy session_notes_clinical_update on psychology.session_notes for update to authenticated
using(core.has_org_permission(organization_id,'psychology.clinical.supervise') or (
 core.has_org_permission(organization_id,'psychology.clinical.write') and psychology.can_access_patient(organization_id,patient_id)
 and exists(select 1 from psychology.professionals pr where pr.id=author_professional_id and pr.user_id=(select auth.uid()))
))
with check(core.has_org_permission(organization_id,'psychology.clinical.supervise') or (
 core.has_org_permission(organization_id,'psychology.clinical.write') and psychology.can_access_patient(organization_id,patient_id)
 and exists(select 1 from psychology.professionals pr where pr.id=author_professional_id and pr.user_id=(select auth.uid()))
));
