
create or replace function public.save_organization_capacity_profile(
 p_organization_id uuid,
 p_institution_type text,
 p_employee_count integer,
 p_facility_count integer,
 p_operating_model text,
 p_service_lines text[],
 p_inpatient_enabled boolean,
 p_planned_bed_capacity integer default null,
 p_estimated_daily_patients integer default null,
 p_configuration_notes text default null
) returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
 v_user_id uuid := auth.uid();
 v_profile core.organization_capacity_profiles%rowtype;
begin
 if v_user_id is null then raise exception 'Authentication required'; end if;
 if not core.has_org_permission(p_organization_id,'organization.capacity.manage') then
  raise exception 'Insufficient permission to configure organization capacity';
 end if;
 if p_institution_type not in ('medical_office','clinic','polyclinic','hospital','maternity','diagnostic_center','psychology_clinic','rehabilitation_center','day_surgery','hospital_network','other') then
  raise exception 'Invalid institution type';
 end if;
 if p_operating_model not in ('single_facility','multi_facility','network') then
  raise exception 'Invalid operating model';
 end if;
 if p_employee_count is null or p_employee_count not between 1 and 1000000 then
  raise exception 'Employee count must be between 1 and 1000000';
 end if;
 if p_facility_count is null or p_facility_count not between 1 and 10000 then
  raise exception 'Facility count must be between 1 and 10000';
 end if;
 if p_service_lines is null or cardinality(p_service_lines)=0 then
  raise exception 'Select at least one service line';
 end if;
 if p_inpatient_enabled and (p_planned_bed_capacity is null or p_planned_bed_capacity < 1) then
  raise exception 'Planned bed capacity is required when inpatient is enabled';
 end if;
 if not p_inpatient_enabled and p_planned_bed_capacity is not null then
  raise exception 'Bed capacity must be null when inpatient is disabled';
 end if;
 insert into core.organization_capacity_profiles(
  organization_id,institution_type,employee_count,facility_count,operating_model,
  service_lines,inpatient_enabled,planned_bed_capacity,estimated_daily_patients,
  configuration_notes,created_by,updated_by,onboarding_completed,updated_at
 ) values (
  p_organization_id,p_institution_type,p_employee_count,p_facility_count,p_operating_model,
  p_service_lines,p_inpatient_enabled,p_planned_bed_capacity,p_estimated_daily_patients,
  nullif(btrim(p_configuration_notes),''),v_user_id,v_user_id,true,now()
 )
 on conflict(organization_id) do update set
  institution_type=excluded.institution_type,
  employee_count=excluded.employee_count,
  facility_count=excluded.facility_count,
  operating_model=excluded.operating_model,
  service_lines=excluded.service_lines,
  inpatient_enabled=excluded.inpatient_enabled,
  planned_bed_capacity=excluded.planned_bed_capacity,
  estimated_daily_patients=excluded.estimated_daily_patients,
  configuration_notes=excluded.configuration_notes,
  updated_by=v_user_id,
  onboarding_completed=true,
  updated_at=now()
 returning * into v_profile;

 return jsonb_build_object(
  'organization_id',v_profile.organization_id,
  'institution_type',v_profile.institution_type,
  'employee_count',v_profile.employee_count,
  'size_band',v_profile.size_band,
  'facility_count',v_profile.facility_count,
  'operating_model',v_profile.operating_model,
  'service_lines',to_jsonb(v_profile.service_lines),
  'inpatient_enabled',v_profile.inpatient_enabled,
  'planned_bed_capacity',v_profile.planned_bed_capacity,
  'estimated_daily_patients',v_profile.estimated_daily_patients,
  'onboarding_completed',v_profile.onboarding_completed,
  'updated_at',v_profile.updated_at
 );
end;
$$;

create or replace function public.get_organization_capacity_blueprint(p_organization_id uuid)
returns jsonb
language sql
security invoker
set search_path = ''
as $$
 select core.get_organization_capacity_blueprint(p_organization_id);
$$;

revoke all on function public.save_organization_capacity_profile(uuid,text,integer,integer,text,text[],boolean,integer,integer,text) from public,anon;
revoke all on function public.get_organization_capacity_blueprint(uuid) from public,anon;
grant execute on function public.save_organization_capacity_profile(uuid,text,integer,integer,text,text[],boolean,integer,integer,text) to authenticated;
grant execute on function public.get_organization_capacity_blueprint(uuid) to authenticated;
