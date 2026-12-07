
create index if not exists assessments_clinical_encounter_patient_org_fk_idx
  on psychology.assessments (clinical_encounter_id, patient_id, organization_id)
  where clinical_encounter_id is not null;

create index if not exists sessions_clinical_encounter_patient_org_fk_idx
  on psychology.sessions (clinical_encounter_id, patient_id, organization_id)
  where clinical_encounter_id is not null;
