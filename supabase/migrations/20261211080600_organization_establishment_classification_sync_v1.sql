-- Preserve the legacy institution_type while synchronising the richer establishment classification.
-- This is additive and keeps the existing registration RPC and module provisioning flow intact.

create or replace function core.sync_organization_business_classification()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.institutional_nature := case new.entity_nature
    when 'public' then 'public'
    when 'public_private' then 'public_private_partnership'
    when 'nonprofit' then 'non_profit'
    when 'private' then 'private'
    when 'faith_based' then 'private'
    when 'cooperative' then 'private'
    else 'private'
  end;

  new.establishment_type := case new.business_activity
    when 'general_hospital' then 'hospital'
    when 'primary_health_center' then 'health_center'
    when 'general_clinic' then 'general_clinic'
    when 'dental_clinic' then 'specialty_clinic'
    when 'orthopedics_clinic' then 'specialty_clinic'
    when 'psychology_clinic' then 'mental_health_center'
    when 'psychiatry_clinic' then 'mental_health_center'
    when 'medical_office' then 'medical_office'
    when 'polyclinic' then 'polyclinic'
    when 'clinical_laboratory' then 'laboratory'
    when 'imaging_center' then 'imaging_center'
    when 'maternity' then 'maternity'
    when 'rehabilitation_center' then 'rehabilitation_center'
    when 'day_surgery' then 'day_surgery'
    when 'home_care' then 'home_care_provider'
    when 'health_network' then 'health_network'
    else 'other'
  end;

  return new;
end;
$$;

drop trigger if exists trg_sync_organization_business_classification
  on core.organization_business_profiles;

create trigger trg_sync_organization_business_classification
before insert or update of entity_nature, business_activity
on core.organization_business_profiles
for each row
execute function core.sync_organization_business_classification();

-- Backfill existing institutions using their already validated business activity and legal nature.
update core.organization_business_profiles
set entity_nature = entity_nature
where establishment_type is null
   or institutional_nature is null
   or establishment_type is distinct from case business_activity
      when 'general_hospital' then 'hospital'
      when 'primary_health_center' then 'health_center'
      when 'general_clinic' then 'general_clinic'
      when 'dental_clinic' then 'specialty_clinic'
      when 'orthopedics_clinic' then 'specialty_clinic'
      when 'psychology_clinic' then 'mental_health_center'
      when 'psychiatry_clinic' then 'mental_health_center'
      when 'medical_office' then 'medical_office'
      when 'polyclinic' then 'polyclinic'
      when 'clinical_laboratory' then 'laboratory'
      when 'imaging_center' then 'imaging_center'
      when 'maternity' then 'maternity'
      when 'rehabilitation_center' then 'rehabilitation_center'
      when 'day_surgery' then 'day_surgery'
      when 'home_care' then 'home_care_provider'
      when 'health_network' then 'health_network'
      else 'other'
    end;
