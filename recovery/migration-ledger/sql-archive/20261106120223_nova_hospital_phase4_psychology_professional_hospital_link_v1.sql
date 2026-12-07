
begin;

-- Keep the hospital professional record as the canonical clinical identity,
-- while preserving psychology-specific credentials and clinic assignments.
alter table hospital.professionals
  drop constraint if exists professionals_employment_type_check;

alter table hospital.professionals
  add constraint professionals_employment_type_check
  check (employment_type in ('employee','contractor','visiting','intern','other'));

alter table psychology.professionals
  add column if not exists hospital_professional_id uuid;

create unique index if not exists psychology_professionals_hospital_link_uq
  on psychology.professionals(hospital_professional_id)
  where hospital_professional_id is not null;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid='psychology.professionals'::regclass
      and conname='psychology_professionals_hospital_professional_fk'
  ) then
    alter table psychology.professionals
      add constraint psychology_professionals_hospital_professional_fk
      foreign key (hospital_professional_id,organization_id)
      references hospital.professionals(id,organization_id)
      on delete restrict;
  end if;
end $$;

comment on column psychology.professionals.hospital_professional_id is
  'Ligação opcional ao registo profissional hospitalar canónico; mantém os dados específicos de Psicologia neste módulo.';

-- "other" is deliberately used as an unclassified employment relationship;
-- the profile remains pending and receives no facility/department access.
insert into hospital.professionals (
  organization_id, facility_id, department_id, user_id,
  professional_code, full_name, professional_type, specialty,
  employment_type, status, created_by
)
select
  p.organization_id,
  c.facility_id,
  c.department_id,
  p.user_id,
  p.professional_code,
  p.full_name,
  'psychologist',
  'Psicologia Clínica',
  'other',
  'pending',
  p.created_by
from psychology.professionals p
join psychology.professional_clinics pc
  on pc.professional_id=p.id
 and pc.organization_id=p.organization_id
 and pc.status='active'
join psychology.clinics c
  on c.id=pc.clinic_id
 and c.organization_id=pc.organization_id
where p.professional_code='PSY-TEST-0001'
  and p.organization_id='116dfb29-ec22-4aef-9eb3-cc5f5cd064eb'
  and p.user_id='73841a10-0f36-47f1-9d70-6ec6c471a67d'
  and c.operating_mode='hospital_department'
  and c.facility_id is not null
  and c.department_id is not null
  and not exists (
    select 1 from hospital.professionals hp
    where hp.organization_id=p.organization_id
      and (hp.user_id=p.user_id or hp.professional_code=p.professional_code)
  )
on conflict (organization_id,user_id) do nothing;

update psychology.professionals p
set hospital_professional_id=hp.id,
    updated_at=now()
from hospital.professionals hp
where p.organization_id=hp.organization_id
  and p.user_id=hp.user_id
  and p.professional_code=hp.professional_code
  and p.professional_code='PSY-TEST-0001'
  and p.organization_id='116dfb29-ec22-4aef-9eb3-cc5f5cd064eb'
  and p.hospital_professional_id is null;

commit;
