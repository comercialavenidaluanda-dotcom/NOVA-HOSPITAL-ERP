-- Expose linked business/financing models in the existing institutional blueprint API.
CREATE OR REPLACE FUNCTION core.get_organization_capacity_blueprint(p_organization_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
 v_profile core.organization_capacity_profiles%rowtype;
 v_business core.organization_business_profiles%rowtype;
 v_specialties jsonb;
 v_business_models jsonb;
 v_departments jsonb;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if not core.has_org_permission(p_organization_id,'organization.capacity.read') then
  raise exception 'Insufficient permission to view organization capacity';
 end if;
 select * into v_profile from core.organization_capacity_profiles
 where organization_id=p_organization_id;
 if not found then raise exception 'Organization capacity profile not configured'; end if;
 select * into v_business from core.organization_business_profiles
 where organization_id=p_organization_id;
 select coalesce(jsonb_agg(os.specialty_code order by os.specialty_code),'[]'::jsonb)
 into v_specialties
 from core.organization_specialties os
 where os.organization_id=p_organization_id and os.enabled=true;
 select coalesce(jsonb_agg(jsonb_build_object(
  'code',bm.business_model_code,
  'display_name',catalog.display_name,
  'description',catalog.description,
  'is_primary',bm.is_primary
 ) order by bm.is_primary desc,catalog.sort_order),'[]'::jsonb)
 into v_business_models
 from core.organization_business_models bm
 join core.health_business_model_catalog catalog
   on catalog.code=bm.business_model_code and catalog.is_active=true
 where bm.organization_id=p_organization_id;
 select coalesce(jsonb_agg(jsonb_build_object(
  'department_code',d.department_code,'name',d.name,'department_type',d.department_type,'status',d.status
 ) order by d.name),'[]'::jsonb)
 into v_departments
 from core.departments d
 join core.facilities f on f.id=d.facility_id and f.organization_id=d.organization_id
 where d.organization_id=p_organization_id and d.status='active';
 return jsonb_build_object(
  'organization_id',p_organization_id,
  'institution_type',v_profile.institution_type,
  'employee_count',v_profile.employee_count,
  'size_band',v_profile.size_band,
  'facility_count',v_profile.facility_count,
  'operating_model',v_profile.operating_model,
  'service_lines',to_jsonb(v_profile.service_lines),
  'inpatient_enabled',v_profile.inpatient_enabled,
  'planned_bed_capacity',v_profile.planned_bed_capacity,
  'estimated_daily_patients',v_profile.estimated_daily_patients,
  'business_activity',v_business.business_activity,
  'institutional_nature',v_business.institutional_nature,
  'entity_nature',v_business.entity_nature,
  'legal_form',v_business.legal_form,
  'business_model',v_business.business_model,
  'funding_sources',to_jsonb(v_business.funding_sources),
  'public_administration_level',v_business.public_administration_level,
  'parent_organization_name',v_business.parent_organization_name,
  'public_service_contract',v_business.public_service_contract,
  'specialties',v_specialties,
  'business_models',v_business_models,
  'active_departments',v_departments,
  'provisioning_mode','manual_confirmation_required'
 );
end;
$function$
;
