-- Read-only recommendation of commercial plan, capacity and module package by institution profile.
CREATE OR REPLACE FUNCTION core.get_organization_commercial_recommendation(p_organization_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare
  v_capacity core.organization_capacity_profiles%rowtype;
  v_business core.organization_business_profiles%rowtype;
  v_plan core.saas_plan_catalog%rowtype;
  v_plan_code text;
  v_module_codes text[];
  v_module_details jsonb;
  v_public_addons text[] := '{}'::text[];
  v_is_public boolean := false;
  v_existing_selection jsonb;
  v_reasons text[] := '{}'::text[];
begin
  if auth.uid() is null then
    raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000';
  end if;
  if not core.has_org_permission(p_organization_id,'org.manage') then
    raise exception 'PERMISSION_DENIED' using errcode='42501';
  end if;

  select * into v_capacity
    from core.organization_capacity_profiles
   where organization_id=p_organization_id;
  if not found then
    raise exception 'ORGANIZATION_CAPACITY_PROFILE_NOT_FOUND' using errcode='P0002';
  end if;

  select * into v_business
    from core.organization_business_profiles
   where organization_id=p_organization_id;

  v_is_public := coalesce(v_business.entity_nature='public',false)
              or coalesce(v_business.institutional_nature='public',false)
              or coalesce(v_business.business_model='public_budget',false);

  if v_capacity.facility_count > 5 or v_capacity.employee_count > 40 then
    v_plan_code := 'enterprise';
    v_reasons := array_append(v_reasons,'CAPACITY_ABOVE_INSTITUTIONAL_LIMIT');
  elsif v_capacity.inpatient_enabled
     or v_capacity.facility_count > 2
     or v_capacity.employee_count > 15
     or v_is_public then
    v_plan_code := 'institutional';
    if v_capacity.inpatient_enabled then v_reasons:=array_append(v_reasons,'INPATIENT_SERVICES'); end if;
    if v_capacity.facility_count > 2 then v_reasons:=array_append(v_reasons,'MULTI_FACILITY'); end if;
    if v_capacity.employee_count > 15 then v_reasons:=array_append(v_reasons,'STAFF_CAPACITY'); end if;
    if v_is_public then v_reasons:=array_append(v_reasons,'PUBLIC_SECTOR_CONTRACT'); end if;
  elsif v_capacity.facility_count > 1 or v_capacity.employee_count > 5 then
    v_plan_code := 'professional';
    v_reasons := array_append(v_reasons,'GROWING_CLINIC_OR_SPECIALTY_CENTER');
  else
    v_plan_code := 'essential';
    v_reasons := array_append(v_reasons,'SMALL_SINGLE_FACILITY');
  end if;

  select * into v_plan
    from core.saas_plan_catalog
   where plan_code=v_plan_code and commercial_status='active';
  if not found then
    raise exception 'RECOMMENDED_PLAN_NOT_AVAILABLE' using errcode='P0002';
  end if;

  v_module_codes := array['corporate_management','patient_management','clinical_management','financial_management']::text[];

  if v_capacity.service_lines && array['laboratory','imaging']::text[] then
    v_module_codes := array_append(v_module_codes,'diagnostics');
  end if;
  if v_capacity.service_lines && array['inpatient','emergency','surgery','maternity']::text[] then
    v_module_codes := array_append(v_module_codes,'hospital_operations');
  end if;
  if 'pharmacy'=any(v_capacity.service_lines) then
    v_module_codes := array_append(v_module_codes,'enterprise_operations');
  end if;
  if v_capacity.facility_count>1 or v_capacity.employee_count>15 or v_is_public then
    v_module_codes := array_append(v_module_codes,'intelligence_compliance');
  end if;
  select coalesce(array_agg(distinct x),'{}'::text[])
    into v_module_codes
    from unnest(v_module_codes) x;

  select coalesce(jsonb_agg(jsonb_build_object(
    'module_code',m.module_code,
    'display_name',m.display_name,
    'description',m.description,
    'monthly_price_reference',m.price_amount,
    'currency_code',m.currency_code
  ) order by m.sort_order),'[]'::jsonb)
    into v_module_details
    from core.saas_module_catalog m
   where m.module_code=any(v_module_codes) and m.is_active=true;

  if v_is_public then
    v_public_addons:=array['public_budget','public_commitments','public_procurement','public_reporting']::text[];
  end if;

  select to_jsonb(s) into v_existing_selection
    from core.organization_commercial_selections s
   where s.organization_id=p_organization_id;

  return jsonb_build_object(
    'organization_id',p_organization_id,
    'institution_type',v_capacity.institution_type,
    'employee_count',v_capacity.employee_count,
    'facility_count',v_capacity.facility_count,
    'inpatient_enabled',v_capacity.inpatient_enabled,
    'public_sector',v_is_public,
    'recommended_plan',jsonb_build_object(
      'plan_code',v_plan.plan_code,
      'display_name',v_plan.display_name,
      'description',v_plan.description,
      'max_users',v_plan.max_users,
      'max_facilities',v_plan.max_facilities,
      'max_devices',v_plan.max_devices,
      'max_concurrent_sessions',v_plan.max_concurrent_sessions,
      'backup_frequency_hours',v_plan.backup_frequency_hours,
      'backup_retention_days',v_plan.backup_retention_days,
      'support_level',v_plan.support_level,
      'price_requires_commercial_confirmation',true
    ),
    'recommendation_reasons',to_jsonb(v_reasons),
    'recommended_modules',v_module_details,
    'legacy_plan_module_codes',to_jsonb(v_plan.included_modules),
    'recommended_public_addons',to_jsonb(v_public_addons),
    'public_sector_contract_required',v_is_public,
    'existing_commercial_selection',coalesce(v_existing_selection,'null'::jsonb),
    'activation_mode','manual_commercial_approval',
    'automatic_billing',false,
    'automatic_module_entitlement',false
  );
end;
$function$
;
REVOKE ALL ON FUNCTION core.get_organization_commercial_recommendation(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION core.get_organization_commercial_recommendation(uuid) TO authenticated;
