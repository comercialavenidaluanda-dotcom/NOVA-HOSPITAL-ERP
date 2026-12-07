
begin;

insert into core.permissions(permission_code,description,domain)
values
 ('patients.intake.register','Registar novos pacientes e iniciar admissão','patients'),
 ('patients.guardians.verify','Validar documentação de autoridade parental ou representação legal','patients'),
 ('patients.consents.manage','Registar e gerir consentimentos informados','patients')
on conflict(permission_code) do nothing;

alter table patient.guardian_patient_links
  add column if not exists legal_authority_verified_at timestamptz,
  add column if not exists legal_authority_verified_by uuid references auth.users(id),
  add column if not exists legal_authority_evidence_path text;

alter table patient.guardian_patient_links
  add constraint guardian_legal_verification_consistency_ck
  check (
    (legal_authority_verified_at is null and legal_authority_verified_by is null and legal_authority_evidence_path is null)
    or
    (legal_authority_verified_at is not null and legal_authority_verified_by is not null
     and legal_authority_evidence_path is not null and length(btrim(legal_authority_evidence_path)) > 0)
  ) not valid;

create or replace function patient.guard_guardian_consent_grant()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, patient
as $$
declare v_link patient.guardian_patient_links%rowtype;
begin
  if new.status = 'granted' then
    if new.guardian_patient_link_id is null then
      raise exception 'A verified guardian-patient link is required for guardian consent' using errcode='23514';
    end if;
    select * into v_link
    from patient.guardian_patient_links
    where id = new.guardian_patient_link_id
      and organization_id = new.organization_id
      and patient_id = new.patient_id
      and guardian_id = new.guardian_id
      and status = 'active'
      and has_legal_authority = true
      and legal_authority_verified_at is not null
      and legal_authority_verified_by is not null
      and legal_authority_evidence_path is not null;
    if not found then
      raise exception 'Guardian legal authority has not been verified' using errcode='23514';
    end if;
    if new.signed_at is null or new.evidence_document_path is null
       or length(btrim(new.evidence_document_path)) = 0 then
      raise exception 'Signed consent and evidence document are required' using errcode='23514';
    end if;
  end if;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists guardian_consents_grant_guard on patient.guardian_consents;
create trigger guardian_consents_grant_guard
before insert or update of status, guardian_patient_link_id, patient_id, guardian_id,
  organization_id, signed_at, evidence_document_path
on patient.guardian_consents
for each row execute function patient.guard_guardian_consent_grant();

revoke all on function patient.guard_guardian_consent_grant() from public,anon,authenticated;

create or replace function patient.register_patient_intake(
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
  p_guardian_email text default null
)
returns table(patient_id uuid, patient_number text, guardian_id uuid, guardian_link_id uuid, consent_id uuid, requires_legal_review boolean)
language plpgsql
security definer
set search_path = pg_catalog, auth, core, patient
as $$
declare
  v_patient_id uuid;
  v_patient_number text;
  v_guardian_id uuid;
  v_link_id uuid;
  v_consent_id uuid;
  v_is_minor boolean;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode='28000';
  end if;
  if not core.has_org_permission(p_organization_id,'patients.intake.register')
     and not core.has_org_permission(p_organization_id,'patients.directory.register')
     and not core.has_org_permission(p_organization_id,'patients.directory.manage') then
    raise exception 'Patient intake permission required' using errcode='42501';
  end if;
  if p_full_name is null or length(btrim(p_full_name)) < 2 or length(btrim(p_full_name)) > 200 then
    raise exception 'Valid patient full name is required' using errcode='22023';
  end if;
  if p_birth_date is not null and p_birth_date > current_date then
    raise exception 'Birth date cannot be in the future' using errcode='22023';
  end if;
  if p_address is null or jsonb_typeof(p_address) <> 'object' then
    raise exception 'Address must be a JSON object' using errcode='22023';
  end if;

  v_is_minor := p_birth_date is not null and p_birth_date > (current_date - interval '18 years')::date;
  if v_is_minor and (p_guardian_full_name is null or length(btrim(p_guardian_full_name)) < 2
      or p_guardian_relationship is null) then
    raise exception 'A minor requires guardian identification and relationship' using errcode='23514';
  end if;

  if p_birth_date is not null and exists (
    select 1 from patient.records r
    where r.organization_id=p_organization_id
      and lower(btrim(r.full_name))=lower(btrim(p_full_name))
      and r.birth_date=p_birth_date
      and r.record_status <> 'merged'
  ) then
    raise exception 'Potential duplicate patient: search the central registry before creating a new record' using errcode='23505';
  end if;
  if p_birth_date is null and p_phone is not null and exists (
    select 1 from patient.records r
    where r.organization_id=p_organization_id
      and regexp_replace(coalesce(r.contact_phone,''),'[^0-9]','','g') =
          regexp_replace(p_phone,'[^0-9]','','g')
      and length(regexp_replace(p_phone,'[^0-9]','','g')) >= 8
      and r.record_status <> 'merged'
  ) then
    raise exception 'Potential duplicate patient by phone: search the central registry before creating a new record' using errcode='23505';
  end if;

  v_patient_number := 'NOVA-' || to_char(current_date,'YYYY') || '-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,10));
  insert into patient.records(
    organization_id,patient_number,full_name,preferred_name,birth_date,sex,
    contact_phone,contact_email,address,record_status,registration_source,created_by,updated_at
  ) values (
    p_organization_id,v_patient_number,btrim(p_full_name),nullif(btrim(p_preferred_name),''),
    p_birth_date,nullif(btrim(p_sex),''),nullif(btrim(p_phone),''),nullif(lower(btrim(p_email)),''),
    p_address,'active','reception_intake',auth.uid(),now()
  ) returning id into v_patient_id;

  if p_guardian_full_name is not null and length(btrim(p_guardian_full_name)) >= 2 then
    insert into patient.guardians(
      organization_id,full_name,phone,email,status,created_by,updated_at
    ) values (
      p_organization_id,btrim(p_guardian_full_name),nullif(btrim(p_guardian_phone),''),
      nullif(lower(btrim(p_guardian_email)),''),'active',auth.uid(),now()
    ) returning id into v_guardian_id;

    insert into patient.guardian_patient_links(
      organization_id,patient_id,guardian_id,relationship_type,is_primary,
      has_legal_authority,may_receive_reports,may_book_sessions,status
    ) values (
      p_organization_id,v_patient_id,v_guardian_id,p_guardian_relationship,true,
      false,false,false,'active'
    ) returning id into v_link_id;

    if v_is_minor then
      insert into patient.guardian_consents(
        organization_id,patient_id,guardian_id,guardian_patient_link_id,
        consent_type,status,recorded_by,metadata
      ) values (
        p_organization_id,v_patient_id,v_guardian_id,v_link_id,
        'clinical_care_minor','pending',auth.uid(),
        jsonb_build_object('origin','patient_intake','legal_authority_verified',false)
      ) returning id into v_consent_id;
    end if;
  end if;

  return query select v_patient_id,v_patient_number,v_guardian_id,v_link_id,v_consent_id,v_is_minor;
end;
$$;

create or replace function patient.verify_guardian_legal_authority(
  p_guardian_link_id uuid,
  p_evidence_document_path text
)
returns uuid
language plpgsql
security definer
set search_path = pg_catalog, auth, core, patient
as $$
declare v_link patient.guardian_patient_links%rowtype;
begin
  if auth.uid() is null then raise exception 'Authentication required' using errcode='28000'; end if;
  if p_evidence_document_path is null or length(btrim(p_evidence_document_path)) < 3
     or length(p_evidence_document_path) > 1000 then
    raise exception 'Legal authority evidence reference is required' using errcode='22023';
  end if;
  select * into v_link from patient.guardian_patient_links
  where id=p_guardian_link_id for update;
  if not found then raise exception 'Guardian link not found' using errcode='P0002'; end if;
  if not core.has_org_permission(v_link.organization_id,'patients.guardians.verify') then
    raise exception 'Guardian verification permission required' using errcode='42501';
  end if;
  update patient.guardian_patient_links
  set has_legal_authority=true,
      legal_authority_verified_at=now(),
      legal_authority_verified_by=auth.uid(),
      legal_authority_evidence_path=btrim(p_evidence_document_path)
  where id=p_guardian_link_id;
  return p_guardian_link_id;
end;
$$;

create or replace function patient.record_guardian_consent(
  p_guardian_link_id uuid,
  p_consent_type text,
  p_status text,
  p_signed_at timestamptz default null,
  p_evidence_document_path text default null,
  p_expires_at timestamptz default null
)
returns uuid
language plpgsql
security definer
set search_path = pg_catalog, auth, core, patient
as $$
declare v_link patient.guardian_patient_links%rowtype; v_consent_id uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required' using errcode='28000'; end if;
  if p_consent_type is null or length(btrim(p_consent_type)) not between 2 and 100 then
    raise exception 'Invalid consent type' using errcode='22023';
  end if;
  if p_status not in ('pending','granted','denied','withdrawn','expired') then
    raise exception 'Invalid consent status' using errcode='22023';
  end if;
  select * into v_link from patient.guardian_patient_links
  where id=p_guardian_link_id for update;
  if not found then raise exception 'Guardian link not found' using errcode='P0002'; end if;
  if not core.has_org_permission(v_link.organization_id,'patients.consents.manage') then
    raise exception 'Consent management permission required' using errcode='42501';
  end if;
  if p_status='granted' and (
    not v_link.has_legal_authority or v_link.legal_authority_verified_at is null
    or p_signed_at is null or p_evidence_document_path is null
    or length(btrim(p_evidence_document_path))=0
  ) then
    raise exception 'Verified legal authority, signed date and consent evidence are required' using errcode='23514';
  end if;
  insert into patient.guardian_consents(
    organization_id,patient_id,guardian_id,guardian_patient_link_id,
    consent_type,status,signed_at,expires_at,evidence_document_path,recorded_by,
    metadata,updated_at
  ) values (
    v_link.organization_id,v_link.patient_id,v_link.guardian_id,v_link.id,
    btrim(p_consent_type),p_status,p_signed_at,p_expires_at,
    nullif(btrim(p_evidence_document_path),''),auth.uid(),
    jsonb_build_object('recorded_via','consent_workflow'),now()
  ) returning id into v_consent_id;
  return v_consent_id;
end;
$$;

revoke all on function patient.register_patient_intake(uuid,text,date,text,text,text,text,jsonb,text,text,text,text) from public,anon;
revoke all on function patient.verify_guardian_legal_authority(uuid,text) from public,anon;
revoke all on function patient.record_guardian_consent(uuid,text,text,timestamptz,text,timestamptz) from public,anon;
grant execute on function patient.register_patient_intake(uuid,text,date,text,text,text,text,jsonb,text,text,text,text) to authenticated,service_role;
grant execute on function patient.verify_guardian_legal_authority(uuid,text) to authenticated,service_role;
grant execute on function patient.record_guardian_consent(uuid,text,text,timestamptz,text,timestamptz) to authenticated,service_role;

commit;
