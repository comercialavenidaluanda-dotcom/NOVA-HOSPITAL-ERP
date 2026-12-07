
create or replace function core.get_organization_dashboard_analytics(
  p_organization_id uuid,
  p_period text default '30d'
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_today date := (now() at time zone 'Africa/Luanda')::date;
  v_period text := coalesce(p_period, '30d');
  v_start date;
  v_prev_start date;
  v_bucket text;
  v_result jsonb;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not (
    core.has_org_permission(p_organization_id, 'org.manage')
    or core.has_org_permission(p_organization_id, 'organization.capacity.read')
  ) then
    raise exception 'Insufficient permission to view organization dashboard';
  end if;
  if not exists (select 1 from core.organizations where id = p_organization_id and status = 'active') then
    raise exception 'Organization not found or inactive';
  end if;

  if v_period not in ('7d','30d','6m','12m') then
    raise exception 'Invalid dashboard period';
  end if;

  if v_period = '7d' then
    v_start := v_today - 6; v_bucket := 'day';
  elsif v_period = '30d' then
    v_start := v_today - 29; v_bucket := 'day';
  elsif v_period = '6m' then
    v_start := (date_trunc('month', v_today::timestamp) - interval '5 months')::date; v_bucket := 'month';
  else
    v_start := (date_trunc('month', v_today::timestamp) - interval '11 months')::date; v_bucket := 'month';
  end if;
  v_prev_start := (v_start - (v_today - v_start + 1));

  with bucket_rows as (
    select gs::date as bucket_start
    from generate_series(
      case when v_bucket = 'month' then date_trunc('month',v_start::timestamp)::date else v_start end,
      case when v_bucket = 'month' then date_trunc('month',v_today::timestamp)::date else v_today end,
      case when v_bucket = 'month' then interval '1 month' else interval '1 day' end
    ) gs
  ),
  series as (
    select b.bucket_start,
      (select count(*) from patient.records p
        where p.organization_id=p_organization_id
          and (p.created_at at time zone 'Africa/Luanda')::date >= b.bucket_start
          and (p.created_at at time zone 'Africa/Luanda')::date < b.bucket_start + case when v_bucket='month' then interval '1 month' else interval '1 day' end) as patients,
      (select count(*) from clinical.encounters e
        where e.organization_id=p_organization_id
          and (e.opened_at at time zone 'Africa/Luanda')::date >= b.bucket_start
          and (e.opened_at at time zone 'Africa/Luanda')::date < b.bucket_start + case when v_bucket='month' then interval '1 month' else interval '1 day' end) as encounters,
      (select count(*) from patient.reception_visits rv
        where rv.organization_id=p_organization_id
          and rv.arrived_at is not null
          and (rv.arrived_at at time zone 'Africa/Luanda')::date >= b.bucket_start
          and (rv.arrived_at at time zone 'Africa/Luanda')::date < b.bucket_start + case when v_bucket='month' then interval '1 month' else interval '1 day' end) as reception,
      (select count(*) from psychology.appointments ap
        where ap.organization_id=p_organization_id
          and (ap.starts_at at time zone 'Africa/Luanda')::date >= b.bucket_start
          and (ap.starts_at at time zone 'Africa/Luanda')::date < b.bucket_start + case when v_bucket='month' then interval '1 month' else interval '1 day' end) as appointments,
      (select count(*) from hospital.inpatient_admissions ia
        where ia.organization_id=p_organization_id
          and (ia.admitted_at at time zone 'Africa/Luanda')::date >= b.bucket_start
          and (ia.admitted_at at time zone 'Africa/Luanda')::date < b.bucket_start + case when v_bucket='month' then interval '1 month' else interval '1 day' end) as admissions
    from bucket_rows b
  ),
  totals as (
    select
      (select count(*) from patient.records where organization_id=p_organization_id and (created_at at time zone 'Africa/Luanda')::date between v_start and v_today) as patients,
      (select count(*) from clinical.encounters where organization_id=p_organization_id and (opened_at at time zone 'Africa/Luanda')::date between v_start and v_today) as encounters,
      (select count(*) from patient.reception_visits where organization_id=p_organization_id and arrived_at is not null and (arrived_at at time zone 'Africa/Luanda')::date between v_start and v_today) as reception,
      (select count(*) from psychology.appointments where organization_id=p_organization_id and (starts_at at time zone 'Africa/Luanda')::date between v_start and v_today) as appointments,
      (select count(*) from hospital.inpatient_admissions where organization_id=p_organization_id and (admitted_at at time zone 'Africa/Luanda')::date between v_start and v_today) as admissions
  ),
  previous_totals as (
    select
      (select count(*) from patient.records where organization_id=p_organization_id and (created_at at time zone 'Africa/Luanda')::date between v_prev_start and v_start-1) as patients,
      (select count(*) from clinical.encounters where organization_id=p_organization_id and (opened_at at time zone 'Africa/Luanda')::date between v_prev_start and v_start-1) as encounters,
      (select count(*) from patient.reception_visits where organization_id=p_organization_id and arrived_at is not null and (arrived_at at time zone 'Africa/Luanda')::date between v_prev_start and v_start-1) as reception,
      (select count(*) from psychology.appointments where organization_id=p_organization_id and (starts_at at time zone 'Africa/Luanda')::date between v_prev_start and v_start-1) as appointments,
      (select count(*) from hospital.inpatient_admissions where organization_id=p_organization_id and (admitted_at at time zone 'Africa/Luanda')::date between v_prev_start and v_start-1) as admissions
  ),
  beds as (
    select
      count(*) filter (where is_active and status='occupied') as occupied,
      count(*) filter (where is_active and status='available') as available,
      count(*) filter (where is_active and status='reserved') as reserved,
      count(*) filter (where is_active and status='cleaning') as cleaning,
      count(*) filter (where is_active and status in ('maintenance','out_of_service')) as unavailable,
      count(*) filter (where is_active and status not in ('maintenance','out_of_service')) as operational
    from hospital.beds where organization_id=p_organization_id
  ),
  active_admissions as (
    select count(*) as total from hospital.inpatient_admissions
    where organization_id=p_organization_id and status='admitted'
  ),
  capacity as (
    select planned_bed_capacity from core.organization_capacity_profiles where organization_id=p_organization_id
  )
  select jsonb_build_object(
    'period',v_period,
    'period_start',v_start,
    'period_end',v_today,
    'comparison_start',v_prev_start,
    'comparison_end',v_start-1,
    'series',coalesce((select jsonb_agg(jsonb_build_object(
      'date',bucket_start,
      'label',case when v_bucket='month' then to_char(bucket_start,'MM/YYYY') else to_char(bucket_start,'DD/MM') end,
      'patients',patients,'encounters',encounters,'reception',reception,
      'appointments',appointments,'admissions',admissions
    ) order by bucket_start) from series),'[]'::jsonb),
    'totals',to_jsonb(totals),
    'previous_totals',to_jsonb(previous_totals),
    'capacity',jsonb_build_object(
      'occupied_beds',beds.occupied,'available_beds',beds.available,
      'reserved_beds',beds.reserved,'cleaning_beds',beds.cleaning,
      'unavailable_beds',beds.unavailable,'operational_beds',beds.operational,
      'active_admissions',active_admissions.total,
      'planned_bed_capacity',(select planned_bed_capacity from capacity limit 1),
      'occupancy_rate',case when beds.operational>0 then round((beds.occupied::numeric/beds.operational)*100,1) else null end
    ),
    'generated_at',now()
  ) into v_result
  from totals,previous_totals,beds,active_admissions;

  return v_result;
end;
$function$;

create or replace function public.get_organization_dashboard_analytics(
  p_organization_id uuid,
  p_period text default '30d'
) returns jsonb
language sql
set search_path = ''
as $function$
  select core.get_organization_dashboard_analytics(p_organization_id,p_period);
$function$;

revoke all on function core.get_organization_dashboard_analytics(uuid,text) from public, anon;
revoke all on function public.get_organization_dashboard_analytics(uuid,text) from public, anon;
grant execute on function core.get_organization_dashboard_analytics(uuid,text) to authenticated;
grant execute on function public.get_organization_dashboard_analytics(uuid,text) to authenticated;
