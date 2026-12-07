
create or replace function core.reception_list_clinics_internal(p_organization_id uuid)
returns table (clinic_id uuid, clinic_code text, clinic_name text, operating_mode text, timezone text)
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if p_organization_id is null
     or not (core.has_org_permission(p_organization_id, 'reception.queue.read')
             or core.has_org_permission(p_organization_id, 'reception.queue.manage')) then
    raise exception 'Reception clinic access permission required' using errcode = '42501';
  end if;
  return query
  select c.id,c.clinic_code,c.name,c.operating_mode,c.timezone
  from psychology.clinics c
  where c.organization_id=p_organization_id and c.status='active'
  order by c.name;
end;
$function$;

create or replace function core.reception_schedule_internal(
  p_clinic_id uuid,p_from timestamptz,p_to timestamptz
)
returns table (
  appointment_id uuid,patient_id uuid,patient_number text,patient_display_name text,
  starts_at timestamptz,ends_at timestamptz,appointment_kind text,appointment_status text,
  room_label text,reception_visit_id uuid,queue_status text,arrived_at timestamptz
)
language plpgsql
security definer
set search_path = ''
as $function$
declare v_org_id uuid;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if p_from is null or p_to is null or p_to<=p_from or p_to-p_from>interval '7 days' then
    raise exception 'Invalid reception schedule date range (maximum 7 days)' using errcode = '22023';
  end if;
  select c.organization_id into v_org_id
  from psychology.clinics c where c.id=p_clinic_id and c.status='active';
  if v_org_id is null then
    raise exception 'Active clinic not found' using errcode = 'P0002';
  end if;
  if not (core.has_org_permission(v_org_id,'reception.queue.read')
          or core.has_org_permission(v_org_id,'reception.queue.manage')) then
    raise exception 'Reception schedule read permission required' using errcode = '42501';
  end if;
  return query
  select a.id,a.master_patient_id,pr.patient_number,coalesce(pr.preferred_name,pr.full_name),
         a.starts_at,a.ends_at,a.appointment_kind,a.status,a.room_label,rv.id,rv.queue_status,rv.arrived_at
  from psychology.appointments a
  join patient.records pr on pr.id=a.master_patient_id and pr.organization_id=a.organization_id
  left join patient.reception_visits rv on rv.appointment_id=a.id and rv.organization_id=a.organization_id
  where a.organization_id=v_org_id and a.clinic_id=p_clinic_id
    and a.master_patient_id is not null
    and a.starts_at>=p_from and a.starts_at<p_to
    and a.status in ('scheduled','confirmed','checked_in')
  order by a.starts_at,pr.full_name;
end;
$function$;

revoke all on function core.reception_list_clinics_internal(uuid) from public,anon;
revoke all on function core.reception_schedule_internal(uuid,timestamptz,timestamptz) from public,anon;
grant execute on function core.reception_list_clinics_internal(uuid) to authenticated;
grant execute on function core.reception_schedule_internal(uuid,timestamptz,timestamptz) to authenticated;

create or replace function public.api_get_reception_clinics(p_organization_id uuid)
returns table (clinic_id uuid,clinic_code text,clinic_name text,operating_mode text,timezone text)
language sql
security invoker
set search_path = ''
as $function$
  select * from core.reception_list_clinics_internal(p_organization_id);
$function$;

create or replace function public.api_get_reception_schedule(p_clinic_id uuid,p_from timestamptz,p_to timestamptz)
returns table (
  appointment_id uuid,patient_id uuid,patient_number text,patient_display_name text,
  starts_at timestamptz,ends_at timestamptz,appointment_kind text,appointment_status text,
  room_label text,reception_visit_id uuid,queue_status text,arrived_at timestamptz
)
language sql
security invoker
set search_path = ''
as $function$
  select * from core.reception_schedule_internal(p_clinic_id,p_from,p_to);
$function$;

revoke all on function public.api_get_reception_clinics(uuid) from public,anon;
revoke all on function public.api_get_reception_schedule(uuid,timestamptz,timestamptz) from public,anon;
grant execute on function public.api_get_reception_clinics(uuid) to authenticated;
grant execute on function public.api_get_reception_schedule(uuid,timestamptz,timestamptz) to authenticated;
