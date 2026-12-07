
-- Integracao incremental: episodios centrais com avaliacao e sessao de Psicologia.
-- Campos opcionais preservam todos os registos existentes e permitem migracao gradual.
alter table psychology.assessments
  add column if not exists clinical_encounter_id uuid;

alter table psychology.sessions
  add column if not exists clinical_encounter_id uuid;

-- A chave composta garante que o episodio pertence ao mesmo paciente e organizacao.
create unique index if not exists encounters_id_patient_org_uq
  on clinical.encounters (id, patient_id, organization_id);

create index if not exists assessments_clinical_encounter_idx
  on psychology.assessments (clinical_encounter_id, organization_id)
  where clinical_encounter_id is not null;

create index if not exists sessions_clinical_encounter_idx
  on psychology.sessions (clinical_encounter_id, organization_id)
  where clinical_encounter_id is not null;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'assessments_clinical_encounter_patient_fk'
      and conrelid = 'psychology.assessments'::regclass
  ) then
    alter table psychology.assessments
      add constraint assessments_clinical_encounter_patient_fk
      foreign key (clinical_encounter_id, patient_id, organization_id)
      references clinical.encounters (id, patient_id, organization_id)
      on delete restrict;
  end if;

  if not exists (
    select 1 from pg_constraint
    where conname = 'sessions_clinical_encounter_patient_fk'
      and conrelid = 'psychology.sessions'::regclass
  ) then
    alter table psychology.sessions
      add constraint sessions_clinical_encounter_patient_fk
      foreign key (clinical_encounter_id, patient_id, organization_id)
      references clinical.encounters (id, patient_id, organization_id)
      on delete restrict;
  end if;
end $$;

comment on column psychology.assessments.clinical_encounter_id is
  'Episodio clinico central associado; deve pertencer ao mesmo paciente e organizacao.';
comment on column psychology.sessions.clinical_encounter_id is
  'Episodio clinico central associado; deve pertencer ao mesmo paciente e organizacao.';
