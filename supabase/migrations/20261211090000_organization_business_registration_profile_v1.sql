-- NOVA HOSPITAL ERP: differentiated legal entity and healthcare business profile.
-- Additive migration: existing organization and capacity records remain unchanged.

create table if not exists core.organization_business_profiles (
  organization_id uuid primary key references core.organizations(id) on delete cascade,
  entity_nature text not null check (entity_nature in ('public','private','public_private','nonprofit','faith_based','cooperative')),
  business_activity text not null check (business_activity in (
    'general_hospital','primary_health_center','general_clinic','dental_clinic',
    'orthopedics_clinic','psychology_clinic','psychiatry_clinic','medical_office',
    'polyclinic','clinical_laboratory','imaging_center','maternity',
    'rehabilitation_center','day_surgery','home_care','health_network',
    'health_administration','health_supplier','other_health_service'
  )),
  legal_form text not null check (legal_form in ('public_institution','limited_company','public_limited_company','sole_proprietor','association','foundation','cooperative','faith_entity','other')),
  business_model text not null check (business_model in ('fee_for_service','insurance_contract','public_budget','mixed_funding','subscription','donor_funded','grant_funded','internal_cost_center','other')),
  funding_sources text[] not null default '{}'::text[],
  public_administration_level text check (public_administration_level is null or public_administration_level in ('national','provincial','municipal','autonomous','public_enterprise','not_applicable')),
  parent_organization_name text,
  public_service_contract boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  created_by uuid,
  updated_by uuid
);

alter table core.organization_business_profiles enable row level security;
revoke all on core.organization_business_profiles from anon, authenticated;
grant select, insert, update on core.organization_business_profiles to authenticated;

drop policy if exists organization_business_profiles_read on core.organization_business_profiles;
create policy organization_business_profiles_read on core.organization_business_profiles
for select to authenticated using (core.has_org_permission(organization_id,'organization.capacity.read'));

drop policy if exists organization_business_profiles_insert on core.organization_business_profiles;
create policy organization_business_profiles_insert on core.organization_business_profiles
for insert to authenticated with check (core.has_org_permission(organization_id,'organization.capacity.manage'));

drop policy if exists organization_business_profiles_update on core.organization_business_profiles;
create policy organization_business_profiles_update on core.organization_business_profiles
for update to authenticated using (core.has_org_permission(organization_id,'organization.capacity.manage'))
with check (core.has_org_permission(organization_id,'organization.capacity.manage'));

create or replace function core.save_organization_business_profile(
 p_organization_id uuid,p_entity_nature text,p_business_activity text,p_legal_form text,p_business_model text,
 p_funding_sources text[] default '{}'::text[],p_public_administration_level text default null,
 p_parent_organization_name text default null,p_public_service_contract boolean default false
) returns jsonb language plpgsql set search_path = '' as $function$
declare v_profile core.organization_business_profiles%rowtype;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if not core.has_org_permission(p_organization_id,'organization.capacity.manage') then
  raise exception 'Insufficient permission to manage organization business profile';
 end if;
 if p_entity_nature not in ('public','private','public_private','nonprofit','faith_based','cooperative') then raise exception 'Invalid entity nature'; end if;
 if p_business_activity not in ('general_hospital','primary_health_center','general_clinic','dental_clinic','orthopedics_clinic','psychology_clinic','psychiatry_clinic','medical_office','polyclinic','clinical_laboratory','imaging_center','maternity','rehabilitation_center','day_surgery','home_care','health_network','health_administration','health_supplier','other_health_service') then raise exception 'Invalid business activity'; end if;
 if p_legal_form not in ('public_institution','limited_company','public_limited_company','sole_proprietor','association','foundation','cooperative','faith_entity','other') then raise exception 'Invalid legal form'; end if;
 if p_business_model not in ('fee_for_service','insurance_contract','public_budget','mixed_funding','subscription','donor_funded','grant_funded','internal_cost_center','other') then raise exception 'Invalid business model'; end if;
 if p_public_administration_level is not null and p_public_administration_level not in ('national','provincial','municipal','autonomous','public_enterprise','not_applicable') then raise exception 'Invalid public administration level'; end if;
 if coalesce(cardinality(p_funding_sources),0)>8 or not (coalesce(p_funding_sources,'{}'::text[]) <@ array['patient_payments','state_budget','insurance','donations','grants','private_investment','institutional_transfers','other']::text[]) then raise exception 'Invalid funding sources'; end if;
 if p_entity_nature='public' and p_public_administration_level is null then raise exception 'Public administration level is required for public entities'; end if;
 insert into core.organization_business_profiles(organization_id,entity_nature,business_activity,legal_form,business_model,funding_sources,public_administration_level,parent_organization_name,public_service_contract,created_by,updated_by,updated_at)
 values(p_organization_id,p_entity_nature,p_business_activity,p_legal_form,p_business_model,coalesce(p_funding_sources,'{}'::text[]),p_public_administration_level,nullif(btrim(p_parent_organization_name),''),coalesce(p_public_service_contract,false),auth.uid(),auth.uid(),now())
 on conflict(organization_id) do update set entity_nature=excluded.entity_nature,business_activity=excluded.business_activity,legal_form=excluded.legal_form,business_model=excluded.business_model,funding_sources=excluded.funding_sources,public_administration_level=excluded.public_administration_level,parent_organization_name=excluded.parent_organization_name,public_service_contract=excluded.public_service_contract,updated_by=auth.uid(),updated_at=now()
 returning * into v_profile;
 return jsonb_build_object('organization_id',v_profile.organization_id,'entity_nature',v_profile.entity_nature,'business_activity',v_profile.business_activity,'legal_form',v_profile.legal_form,'business_model',v_profile.business_model,'funding_sources',to_jsonb(v_profile.funding_sources),'public_administration_level',v_profile.public_administration_level,'parent_organization_name',v_profile.parent_organization_name,'public_service_contract',v_profile.public_service_contract,'updated_at',v_profile.updated_at);
end;$function$;

create or replace function core.get_organization_business_profile(p_organization_id uuid)
returns jsonb language plpgsql set search_path = '' as $function$
declare v_profile core.organization_business_profiles%rowtype;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if not core.has_org_permission(p_organization_id,'organization.capacity.read') then raise exception 'Insufficient permission to read organization business profile'; end if;
 select * into v_profile from core.organization_business_profiles where organization_id=p_organization_id;
 if not found then return null; end if;
 return jsonb_build_object('organization_id',v_profile.organization_id,'entity_nature',v_profile.entity_nature,'business_activity',v_profile.business_activity,'legal_form',v_profile.legal_form,'business_model',v_profile.business_model,'funding_sources',to_jsonb(v_profile.funding_sources),'public_administration_level',v_profile.public_administration_level,'parent_organization_name',v_profile.parent_organization_name,'public_service_contract',v_profile.public_service_contract);
end;$function$;

create or replace function public.save_organization_business_profile(
 p_organization_id uuid,p_entity_nature text,p_business_activity text,p_legal_form text,p_business_model text,
 p_funding_sources text[] default '{}'::text[],p_public_administration_level text default null,
 p_parent_organization_name text default null,p_public_service_contract boolean default false
) returns jsonb language sql set search_path = '' as $function$
 select core.save_organization_business_profile(p_organization_id,p_entity_nature,p_business_activity,p_legal_form,p_business_model,p_funding_sources,p_public_administration_level,p_parent_organization_name,p_public_service_contract);
$function$;

create or replace function public.get_organization_business_profile(p_organization_id uuid)
returns jsonb language sql set search_path = '' as $function$
 select core.get_organization_business_profile(p_organization_id);
$function$;

revoke all on function core.save_organization_business_profile(uuid,text,text,text,text,text[],text,text,boolean) from public,anon;
revoke all on function core.get_organization_business_profile(uuid) from public,anon;
revoke all on function public.save_organization_business_profile(uuid,text,text,text,text,text[],text,text,boolean) from public,anon;
revoke all on function public.get_organization_business_profile(uuid) from public,anon;
grant execute on function public.save_organization_business_profile(uuid,text,text,text,text,text[],text,text,boolean) to authenticated;
grant execute on function public.get_organization_business_profile(uuid) to authenticated;
