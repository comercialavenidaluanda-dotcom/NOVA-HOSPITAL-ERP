-- Commercial plan selection during institutional onboarding.
-- Prices remain NULL until the official commercial schedule is approved.
create table if not exists core.saas_plan_catalog (
  plan_code text primary key check (plan_code in ('essential','professional','institutional')),
  display_name text not null,
  description text not null,
  price_amount numeric(14,2),
  currency_code text not null default 'AOA',
  billing_period text not null default 'monthly' check (billing_period in ('monthly','annual','custom')),
  commercial_status text not null default 'awaiting_pricing_approval'
    check (commercial_status in ('awaiting_pricing_approval','active','inactive')),
  included_modules text[] not null default '{}',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
insert into core.saas_plan_catalog (plan_code,display_name,description,price_amount,currency_code,billing_period,commercial_status,included_modules)
values
 ('essential','Essencial','Núcleo de atendimento, pacientes e gestão básica da instituição.',null,'AOA','monthly','awaiting_pricing_approval',array['outpatient','patients','reception','finance','security']),
 ('professional','Profissional','Operação clínica ampliada, serviços seleccionados e gestão financeira.',null,'AOA','monthly','awaiting_pricing_approval',array['outpatient','patients','reception','finance','accounting','staff','security']),
 ('institutional','Institucional','Gestão integrada, governação, multiunidade e serviços institucionais.',null,'AOA','monthly','awaiting_pricing_approval',array['outpatient','patients','reception','finance','accounting','staff','security','intelligence','multi_facility_management'])
on conflict (plan_code) do update set display_name=excluded.display_name,description=excluded.description,included_modules=excluded.included_modules,updated_at=now();

create table if not exists core.organization_commercial_selections (
  organization_id uuid primary key references core.organizations(id) on delete cascade,
  plan_code text not null references core.saas_plan_catalog(plan_code),
  add_on_modules text[] not null default '{}',
  commercial_status text not null default 'pending_quote'
    check (commercial_status in ('pending_quote','quoted','accepted','rejected','active','cancelled')),
  quotation_reference text,
  quoted_amount numeric(14,2),
  currency_code text not null default 'AOA',
  billing_period text not null default 'monthly',
  created_by uuid not null references auth.users(id),
  updated_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table core.organization_commercial_selections enable row level security;
alter table core.organization_commercial_selections force row level security;
revoke all on core.organization_commercial_selections from anon, authenticated;
revoke all on core.saas_plan_catalog from anon, authenticated;

CREATE OR REPLACE FUNCTION core.register_organization_account(p_registration jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_user_id uuid := auth.uid();
  v_auth_email text;
  v_email_confirmed_at timestamptz;
  v_legal_name text;
  v_display_name text;
  v_slug text;
  v_tax_identifier text;
  v_contact_email text;
  v_contact_phone text;
  v_address_line text;
  v_city text;
  v_province text;
  v_website text;
  v_admin_name text;
  v_admin_job_title text;
  v_institution_type text;
  v_employee_count integer;
  v_facility_count integer;
  v_operating_model text;
  v_service_lines text[];
  v_inpatient_enabled boolean;
  v_bed_capacity integer;
  v_daily_patients integer;
  v_country_code text;
  v_notes text;
  v_organization_id uuid;
  v_role_id uuid;
  v_template_role_id uuid;
  v_size_band text;
  v_business_profile jsonb := p_registration->'business_profile';
begin
  if v_user_id is null then
    raise exception 'Authentication required';
  end if;

  select u.email, u.email_confirmed_at
    into v_auth_email, v_email_confirmed_at
  from auth.users u
  where u.id = v_user_id
    and u.deleted_at is null;

  if v_auth_email is null or v_email_confirmed_at is null then
    raise exception 'Email verification required before institutional registration';
  end if;

  if p_registration is null or jsonb_typeof(p_registration) <> 'object' then
    raise exception 'Invalid institutional registration payload';
  end if;

  v_legal_name := nullif(btrim(p_registration->>'legal_name'), '');
  v_display_name := nullif(btrim(p_registration->>'display_name'), '');
  v_slug := lower(nullif(btrim(p_registration->>'slug'), ''));
  v_tax_identifier := nullif(upper(btrim(p_registration->>'tax_identifier')), '');
  v_contact_email := lower(nullif(btrim(p_registration->>'contact_email'), ''));
  v_contact_phone := nullif(btrim(p_registration->>'contact_phone'), '');
  v_address_line := nullif(btrim(p_registration->>'address_line'), '');
  v_city := nullif(btrim(p_registration->>'city'), '');
  v_province := nullif(btrim(p_registration->>'province'), '');
  v_website := nullif(btrim(p_registration->>'website'), '');
  v_admin_name := nullif(btrim(p_registration->>'administrator_full_name'), '');
  v_admin_job_title := nullif(btrim(p_registration->>'administrator_job_title'), '');
  v_country_code := upper(coalesce(nullif(btrim(p_registration->>'country_code'), ''), 'AO'));
  v_institution_type := nullif(btrim(p_registration->>'institution_type'), '');
  v_notes := nullif(btrim(p_registration->>'configuration_notes'), '');

  if v_legal_name is null or v_display_name is null or v_slug is null
     or v_tax_identifier is null or v_contact_email is null or v_contact_phone is null
     or v_address_line is null or v_city is null or v_admin_name is null then
    raise exception 'Required institution, tax, contact, address and administrator fields are missing';
  end if;

  if length(v_legal_name) > 200 or length(v_display_name) > 120
     or length(v_admin_name) > 160 or length(v_contact_phone) > 40
     or length(v_address_line) > 300 or length(v_tax_identifier) > 40 then
    raise exception 'One or more registration fields exceed the allowed length';
  end if;

  if v_slug !~ '^[a-z0-9]+(-[a-z0-9]+)*$' or length(v_slug) < 3 or length(v_slug) > 80 then
    raise exception 'Invalid institution web identifier';
  end if;

  if v_country_code !~ '^[A-Z]{2}$' then
    raise exception 'Invalid country code';
  end if;

  if v_contact_email !~* '^[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}$' then
    raise exception 'Invalid institutional contact email';
  end if;

  if v_institution_type not in (
    'medical_office','clinic','polyclinic','hospital','maternity',
    'diagnostic_center','psychology_clinic','rehabilitation_center',
    'day_surgery','hospital_network','other'
  ) then
    raise exception 'Invalid institution type';
  end if;

  v_employee_count := nullif(p_registration->>'employee_count','')::integer;
  v_facility_count := coalesce(nullif(p_registration->>'facility_count','')::integer, 1);
  v_operating_model := coalesce(nullif(p_registration->>'operating_model',''), 'single_facility');
  v_inpatient_enabled := coalesce(nullif(p_registration->>'inpatient_enabled','')::boolean, false);
  v_bed_capacity := nullif(p_registration->>'planned_bed_capacity','')::integer;
  v_daily_patients := nullif(p_registration->>'estimated_daily_patients','')::integer;

  if jsonb_typeof(p_registration->'service_lines') <> 'array' then
    raise exception 'Select at least one institutional service';
  end if;

  select array_agg(distinct s.value order by s.value)
    into v_service_lines
  from jsonb_array_elements_text(p_registration->'service_lines') as s(value);

  if v_employee_count is null or v_employee_count not between 1 and 1000000 then
    raise exception 'Employee count must be between 1 and 1000000';
  end if;

  if v_facility_count not between 1 and 10000 then
    raise exception 'Facility count must be between 1 and 10000';
  end if;

  if v_operating_model not in ('single_facility','multi_facility','network') then
    raise exception 'Invalid operating model';
  end if;

  if cardinality(v_service_lines) = 0
     or not (v_service_lines <@ array[
       'outpatient','inpatient','emergency','surgery','maternity','pediatrics',
       'laboratory','imaging','pharmacy','psychology','rehabilitation','home_care'
     ]::text[]) then
    raise exception 'Invalid or empty service selection';
  end if;

  if v_inpatient_enabled <> ('inpatient' = any(v_service_lines)) then
    raise exception 'Inpatient service selection must match inpatient option';
  end if;

  if v_inpatient_enabled and (v_bed_capacity is null or v_bed_capacity not between 1 and 100000) then
    raise exception 'Planned bed capacity is required when inpatient is enabled';
  end if;

  if not v_inpatient_enabled and v_bed_capacity is not null then
    raise exception 'Bed capacity must be empty when inpatient is disabled';
  end if;

  if (v_facility_count = 1 and v_operating_model <> 'single_facility')
     or (v_facility_count > 1 and v_operating_model not in ('multi_facility','network')) then
    raise exception 'Operating model does not match facility count';
  end if;

  if v_daily_patients is not null and v_daily_patients not between 1 and 1000000 then
    raise exception 'Estimated daily patients must be between 1 and 1000000';
  end if;

  if exists (
    select 1 from core.organizations o where o.slug = v_slug
  ) then
    raise exception 'Institution identifier already exists';
  end if;

  if exists (
    select 1 from core.organization_registration_profiles r
    where upper(btrim(r.tax_identifier)) = v_tax_identifier
  ) then
    raise exception 'An institution with this tax identifier is already registered';
  end if;

  insert into core.organizations (
    legal_name, display_name, slug, country_code, default_currency,
    default_locale, default_timezone, status, created_by
  ) values (
    v_legal_name, v_display_name, v_slug, v_country_code,
    case when v_country_code = 'AO' then 'AOA' else 'USD' end,
    case when v_country_code = 'AO' then 'pt-AO' else 'en' end,
    case when v_country_code = 'AO' then 'Africa/Luanda' else 'UTC' end,
    'active', v_user_id
  )
  returning id into v_organization_id;

  insert into core.user_profiles (user_id, full_name, locale, status)
  values (v_user_id, v_admin_name, case when v_country_code = 'AO' then 'pt-AO' else 'en' end, 'active')
  on conflict (user_id) do update
    set full_name = coalesce(core.user_profiles.full_name, excluded.full_name);

  if exists (
    select 1 from core.user_profiles p
    where p.user_id = v_user_id and p.status <> 'active'
  ) then
    raise exception 'This user profile is not active';
  end if;

  insert into core.organization_registration_profiles (
    organization_id, tax_identifier, commercial_registration_number,
    contact_email, contact_phone, address_line, city, province, website,
    administrator_full_name, administrator_job_title, registration_status
  ) values (
    v_organization_id, v_tax_identifier,
    nullif(btrim(p_registration->>'commercial_registration_number'), ''),
    v_contact_email, v_contact_phone, v_address_line, v_city, v_province, v_website,
    v_admin_name, v_admin_job_title, 'submitted'
  );

  insert into core.organization_capacity_profiles (
    organization_id, institution_type, employee_count, facility_count,
    operating_model, service_lines, inpatient_enabled, planned_bed_capacity,
    estimated_daily_patients, configuration_notes, created_by, updated_by,
    onboarding_completed
  ) values (
    v_organization_id, v_institution_type, v_employee_count, v_facility_count,
    v_operating_model, v_service_lines, v_inpatient_enabled, v_bed_capacity,
    v_daily_patients, v_notes, v_user_id, v_user_id, false
  )
  returning size_band into v_size_band;

  select r.id into v_template_role_id
  from core.roles r
  where r.role_key = 'group_owner'
    and r.status = 'active'
  order by r.is_system desc, r.created_at
  limit 1;

  if v_template_role_id is null then
    raise exception 'Institution administrator role template is unavailable';
  end if;

  insert into core.roles (
    organization_id, role_key, display_name, description, is_system, status
  ) values (
    v_organization_id, 'organization_owner', 'Administrador Institucional',
    'Administrador principal da instituição, limitado aos dados da própria organização.',
    true, 'active'
  )
  returning id into v_role_id;

  insert into core.role_permissions (role_id, permission_id)
  select v_role_id, rp.permission_id
  from core.role_permissions rp
  where rp.role_id = v_template_role_id
  on conflict do nothing;

  insert into core.organization_memberships (
    organization_id, user_id, role_id, membership_status, activated_at
  ) values (
    v_organization_id, v_user_id, v_role_id, 'active', now()
  );

  -- Save legal nature and business model in the same transaction as registration.
  perform core.save_organization_business_profile(
    v_organization_id,
    coalesce(nullif(v_business_profile->>'entity_nature',''),'private'),
    coalesce(nullif(v_business_profile->>'business_activity',''),
      case v_institution_type
        when 'hospital' then 'general_hospital'
        when 'medical_office' then 'medical_office'
        when 'psychology_clinic' then 'psychology_clinic'
        when 'maternity' then 'maternity'
        when 'diagnostic_center' then 'clinical_laboratory'
        when 'rehabilitation_center' then 'rehabilitation_center'
        when 'polyclinic' then 'polyclinic'
        else 'general_clinic'
      end),
    coalesce(nullif(v_business_profile->>'legal_form',''),
      case when coalesce(v_business_profile->>'entity_nature','private')='public' then 'public_institution' else 'other' end),
    coalesce(nullif(v_business_profile->>'business_model',''),
      case when coalesce(v_business_profile->>'entity_nature','private')='public' then 'public_budget' else 'fee_for_service' end),
    case when jsonb_typeof(v_business_profile->'funding_sources')='array'
      then array(select jsonb_array_elements_text(v_business_profile->'funding_sources'))
      else array['patient_payments']::text[]
    end,
    case when coalesce(v_business_profile->>'entity_nature','private')='public'
      then coalesce(nullif(v_business_profile->>'public_administration_level',''),'national')
      else nullif(v_business_profile->>'public_administration_level','')
    end,
    nullif(btrim(v_business_profile->>'parent_organization_name'),''),
    coalesce((v_business_profile->>'public_service_contract')::boolean,false)
  );

  -- Save requested plan and add-ons in the same transaction; no charge or paid activation occurs.
  if p_registration ? 'commercial_selection' then
    if coalesce(p_registration->'commercial_selection'->>'plan_code','') not in ('essential','professional','institutional') then
      raise exception 'Invalid commercial plan selection';
    end if;
    if jsonb_typeof(coalesce(p_registration->'commercial_selection'->'add_on_modules','[]'::jsonb)) <> 'array' then
      raise exception 'Invalid optional module selection';
    end if;
    if exists (
      select 1
      from jsonb_array_elements_text(coalesce(p_registration->'commercial_selection'->'add_on_modules','[]'::jsonb)) as selected(module_code)
      where selected.module_code not in (
        'dental','orthopedics','psychiatry','insurance_management',
        'public_budget','public_commitments','public_procurement','public_reporting',
        'multi_facility_management','procurement','inventory'
      )
    ) then
      raise exception 'One or more optional modules are not available for selection';
    end if;
    insert into core.organization_commercial_selections (
      organization_id, plan_code, add_on_modules, commercial_status, created_by, updated_by
    ) values (
      v_organization_id,
      p_registration->'commercial_selection'->>'plan_code',
      array(
        select distinct selected.module_code
        from jsonb_array_elements_text(coalesce(p_registration->'commercial_selection'->'add_on_modules','[]'::jsonb)) as selected(module_code)
        order by selected.module_code
      ),
      'pending_quote', v_user_id, v_user_id
    );
  end if;

  return jsonb_build_object(
    'organization_id', v_organization_id,
    'organization_name', v_display_name,
    'organization_slug', v_slug,
    'administrator_user_id', v_user_id,
    'administrator_role', 'organization_owner',
    'membership_status', 'active',
    'registration_status', 'submitted',
    'employee_count', v_employee_count,
    'size_band', v_size_band,
    'facility_count', v_facility_count,
    'onboarding_completed', false,
    'provisioning_started', false,
    'next_step', 'institution_onboarding'
  );
end;
$function$

