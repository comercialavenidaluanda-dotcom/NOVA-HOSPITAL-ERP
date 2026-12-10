
create or replace function core.emergency_queue_internal(
  p_organization_id uuid,
  p_facility_id uuid,
  p_department_id uuid,
  p_from timestamptz,
  p_to timestamptz
)
returns table(
  reception_visit_id uuid,
  patient_id uuid,
  patient_number text,
  patient_display_name text,
  visit_type text,
  visit_reason text,
  department_name text,
  department_type text,
  queue_status text,
  triage_status text,
  triage_level text,
  arrived_at timestamptz,
  appointment_id uuid,
  appointment_starts_at timestamptz,
  appointment_kind text,
  clinic_name text,
  can_assess_triage boolean
)
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode='28000';
  end if;
  if p_from is null or p_to is null or p_to <= p_from or p_to - p_from > interval '7 days' then
    raise exception 'Invalid emergency date range (maximum 7 days)' using errcode='22023';
  end if;
  if not (
    core.has_org_permission(p_organization_id,'reception.queue.read')
    or core.has_org_permission(p_organization_id,'reception.queue.manage')
  ) then
    raise exception 'Emergency queue read permission required' using errcode='42501';
  end if;
  if p_facility_id is null or p_department_id is null then
    raise exception 'Emergency facility and department are required' using errcode='22023';
  end if;
  if not (
    core.has_org_permission(p_organization_id,'clinical.scope.override')
    or core.has_facility_department_access(p_organization_id,p_facility_id,p_department_id)
  ) then
    raise exception 'No access to this emergency department' using errcode='42501';
  end if;

  return query
  select
    rv.id,
    rv.patient_id,
    pr.patient_number,
    coalesce(pr.preferred_name,pr.full_name),
    rv.visit_type,
    rv.visit_reason,
    d.name,
    d.department_type,
    rv.queue_status,
    rv.triage_status,
    ta.triage_level,
    rv.arrived_at,
    rv.appointment_id,
    a.starts_at,
    a.appointment_kind,
    c.name,
    (
      core.has_org_permission(p_organization_id,'triage.assess')
      and exists (
        select 1
        from hospital.professionals hp
        where hp.user_id=auth.uid()
          and hp.organization_id=rv.organization_id
          and hp.facility_id=rv.facility_id
          and hp.department_id=rv.department_id
          and hp.professional_type in ('nurse','physician')
          and hp.status='active'
      )
    )
  from patient.reception_visits rv
  join patient.records pr
    on pr.id=rv.patient_id and pr.organization_id=rv.organization_id
  left join core.departments d
    on d.id=rv.department_id and d.organization_id=rv.organization_id
  left join psychology.appointments a
    on a.id=rv.appointment_id and a.organization_id=rv.organization_id
  left join psychology.clinics c
    on c.id=rv.clinic_id and c.organization_id=rv.organization_id
  left join lateral (
    select x.triage_level
    from patient.reception_triage_assessments x
    where x.organization_id=rv.organization_id
      and x.reception_visit_id=rv.id
    order by x.assessed_at desc
    limit 1
  ) ta on true
  where rv.organization_id=p_organization_id
    and rv.facility_id=p_facility_id
    and rv.department_id=p_department_id
    and rv.visit_type='emergency'
    and rv.arrived_at>=p_from
    and rv.arrived_at<p_to
    and rv.queue_status<>'cancelled'
  order by
    case when rv.triage_status='pending' then 0
         when ta.triage_level='red' then 1
         when ta.triage_level='orange' then 2
         when ta.triage_level='yellow' then 3
         when ta.triage_level='green' then 4
         when ta.triage_level='blue' then 5
         else 6 end,
    rv.arrived_at;
end;
$function$;

revoke all on function core.emergency_queue_internal(uuid,uuid,uuid,timestamptz,timestamptz) from public;
grant execute on function core.emergency_queue_internal(uuid,uuid,uuid,timestamptz,timestamptz) to authenticated, service_role;

create or replace function public.api_get_emergency_queue(
  p_organization_id uuid,
  p_facility_id uuid,
  p_department_id uuid,
  p_from timestamptz,
  p_to timestamptz
)
returns table(
  reception_visit_id uuid,
  patient_id uuid,
  patient_number text,
  patient_display_name text,
  visit_type text,
  visit_reason text,
  department_name text,
  department_type text,
  queue_status text,
  triage_status text,
  triage_level text,
  arrived_at timestamptz,
  appointment_id uuid,
  appointment_starts_at timestamptz,
  appointment_kind text,
  clinic_name text,
  can_assess_triage boolean
)
language sql
set search_path = ''
as $function$
  select * from core.emergency_queue_internal($1,$2,$3,$4,$5);
$function$;

revoke all on function public.api_get_emergency_queue(uuid,uuid,uuid,timestamptz,timestamptz) from public;
grant execute on function public.api_get_emergency_queue(uuid,uuid,uuid,timestamptz,timestamptz) to authenticated, service_role;
