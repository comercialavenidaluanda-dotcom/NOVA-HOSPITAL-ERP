create or replace function patient.register_patient_complete(
  p_organization_id uuid,
  p_full_name text,
  p_birth_date date default null,
  p_sex text default null,
  p_phone text default null,
  p_email text default null,
  p_preferred_name text default null,
  p_address jsonb default '{}'::jsonb,
  p_guardian_full_name text default null,
  p_guardian_relationship text default 'unknown',
  p_guardian_phone text default null,
  p_guardian_email text default null,
  p_national_id_type text default null,
  p_national_id_number text default null,
  p_nationality text default null,
  p_marital_status text default null,
  p_emergency_contact_name text default null,
  p_emergency_contact_phone text default null,
  p_preferred_language text default 'pt-AO'
)
returns table(patient_id uuid, patient_number text, guardian_id uuid, guardian_link_id uuid, consent_id uuid, requires_legal_review boolean)
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_intake record;
  v_phone text;
  v_document text;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  if not core.has_org_permission(p_organization_id,'patients.intake.register')
     and not core.has_org_permission(p_organization_id,'patients.directory.register')
     and not core.has_org_permission(p_organization_id,'patients.directory.manage') then
    raise exception 'Patient intake permission required' using errcode = '42501';
  end if;

  v_phone := regexp_replace(coalesce(p_phone,''),'[^0-9]','','g');
  v_document := regexp_replace(upper(coalesce(p_national_id_number,'')),'\s+','','g');

  if nullif(v_document,'') is not null then
    if p_national_id_type is null then
      raise exception 'NATIONAL_ID_TYPE_REQUIRED' using errcode = '22023';
    end if;
    if exists (
      select 1 from patient.records r
      where r.organization_id = p_organization_id
        and r.record_status <> 'merged'
        and r.national_id_type = p_national_id_type
        and regexp_replace(upper(coalesce(r.national_id_number,'')),'\s+','','g') = v_document
    ) then
      raise exception 'Já existe um paciente registado com este documento de identificação.' using errcode = '23505';
    end if;
  end if;

  if length(v_phone) >= 8 and exists (
    select 1 from patient.records r
    where r.organization_id = p_organization_id
      and r.record_status <> 'merged'
      and regexp_replace(coalesce(r.contact_phone,''),'[^0-9]','','g') = v_phone
      and (
        lower(btrim(r.full_name)) = lower(btrim(coalesce(p_full_name,'')))
        or (p_birth_date is not null and r.birth_date = p_birth_date)
      )
  ) then
    raise exception 'Possível paciente duplicado: já existe um registo com o mesmo telefone e nome ou data de nascimento. Pesquise no directório antes de criar.' using errcode = '23505';
  end if;

  select * into v_intake
  from patient.register_patient_intake(
    p_organization_id,p_full_name,p_birth_date,p_sex,p_phone,p_email,
    p_preferred_name,p_address,p_guardian_full_name,p_guardian_relationship,
    p_guardian_phone,p_guardian_email
  );

  perform patient.update_patient_demographics(
    p_organization_id,v_intake.patient_id,p_national_id_type,
    p_national_id_number,p_nationality,p_marital_status,
    p_emergency_contact_name,p_emergency_contact_phone,p_preferred_language
  );

  return query
  select v_intake.patient_id,v_intake.patient_number,v_intake.guardian_id,
         v_intake.guardian_link_id,v_intake.consent_id,v_intake.requires_legal_review;
end;
$function$;

revoke all on function patient.register_patient_complete(uuid,text,date,text,text,text,text,jsonb,text,text,text,text,text,text,text,text,text,text,text) from public, anon;
grant execute on function patient.register_patient_complete(uuid,text,date,text,text,text,text,jsonb,text,text,text,text,text,text,text,text,text,text,text) to authenticated;

create or replace function public.api_register_patient_complete(
  p_organization_id uuid,
  p_full_name text,
  p_birth_date date default null,
  p_sex text default null,
  p_phone text default null,
  p_email text default null,
  p_preferred_name text default null,
  p_address jsonb default '{}'::jsonb,
  p_guardian_full_name text default null,
  p_guardian_relationship text default 'unknown',
  p_guardian_phone text default null,
  p_guardian_email text default null,
  p_national_id_type text default null,
  p_national_id_number text default null,
  p_nationality text default null,
  p_marital_status text default null,
  p_emergency_contact_name text default null,
  p_emergency_contact_phone text default null,
  p_preferred_language text default 'pt-AO'
)
returns table(patient_id uuid, patient_number text, guardian_id uuid, guardian_link_id uuid, consent_id uuid, requires_legal_review boolean)
language sql
security invoker
set search_path = ''
as $function$
  select * from patient.register_patient_complete(
    p_organization_id,p_full_name,p_birth_date,p_sex,p_phone,p_email,
    p_preferred_name,p_address,p_guardian_full_name,p_guardian_relationship,
    p_guardian_phone,p_guardian_email,p_national_id_type,p_national_id_number,
    p_nationality,p_marital_status,p_emergency_contact_name,
    p_emergency_contact_phone,p_preferred_language
  );
$function$;

revoke all on function public.api_register_patient_complete(uuid,text,date,text,text,text,text,jsonb,text,text,text,text,text,text,text,text,text,text,text) from public, anon;
grant execute on function public.api_register_patient_complete(uuid,text,date,text,text,text,text,jsonb,text,text,text,text,text,text,text,text,text,text,text) to authenticated;
