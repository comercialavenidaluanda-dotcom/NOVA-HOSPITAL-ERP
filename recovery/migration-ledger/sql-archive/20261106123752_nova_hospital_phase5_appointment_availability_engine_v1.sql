
create or replace function psychology.get_available_slots(
  p_organization_id uuid,
  p_clinic_id uuid,
  p_professional_id uuid,
  p_service_id uuid,
  p_local_date date,
  p_patient_id uuid default null
)
returns table(slot_start timestamptz, slot_end timestamptz, duration_minutes integer)
language plpgsql
stable
security invoker
set search_path = pg_catalog, psychology, core, auth
as $$
declare
  v_timezone text;
  v_duration integer;
  v_master_patient_id uuid;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if not (
    core.has_org_permission(p_organization_id, 'psychology.schedule.read')
    or core.has_org_permission(p_organization_id, 'psychology.schedule.manage')
  ) then
    raise exception 'Not authorized to view this schedule' using errcode = '42501';
  end if;

  select c.timezone, s.duration_minutes
    into v_timezone, v_duration
  from psychology.clinics c
  join psychology.services s
    on s.clinic_id = c.id
   and s.organization_id = c.organization_id
   and s.id = p_service_id
   and s.status = 'active'
  join psychology.professionals p
    on p.id = p_professional_id
   and p.organization_id = c.organization_id
   and p.status = 'active'
  join psychology.professional_clinics pc
    on pc.organization_id = c.organization_id
   and pc.clinic_id = c.id
   and pc.professional_id = p.id
   and pc.status = 'active'
  join psychology.professional_services ps
    on ps.organization_id = c.organization_id
   and ps.clinic_id = c.id
   and ps.professional_id = p.id
   and ps.service_id = s.id
   and ps.status = 'active'
  where c.id = p_clinic_id
    and c.organization_id = p_organization_id
    and c.status = 'active';

  if not found then
    raise exception 'Active clinic, professional and service assignment are required'
      using errcode = '23514';
  end if;

  if p_patient_id is not null then
    select master_patient_id into v_master_patient_id
    from psychology.patients
    where id = p_patient_id and organization_id = p_organization_id;
    if not found or v_master_patient_id is null then
      raise exception 'Patient is not linked to the central patient registry'
        using errcode = '23514';
    end if;
  end if;

  return query
  with windows as (
    select
      (p_local_date + a.starts_at_local) at time zone v_timezone as window_start,
      (p_local_date + a.ends_at_local) at time zone v_timezone as window_end,
      a.slot_interval_minutes
    from psychology.professional_availability a
    where a.organization_id = p_organization_id
      and a.clinic_id = p_clinic_id
      and a.professional_id = p_professional_id
      and a.weekday = extract(dow from p_local_date)::integer
      and a.status = 'active'
      and p_local_date >= a.valid_from
      and (a.valid_until is null or p_local_date <= a.valid_until)
  ),
  candidates as (
    select
      w.window_start + make_interval(mins => g.n * w.slot_interval_minutes) as starts_at
    from windows w
    cross join lateral generate_series(
      0,
      greatest(0, floor(extract(epoch from (w.window_end - w.window_start)) / 60 / w.slot_interval_minutes)::integer)
    ) g(n)
  )
  select c.starts_at,
         c.starts_at + make_interval(mins => v_duration),
         v_duration
  from candidates c
  where c.starts_at + make_interval(mins => v_duration) <= (
      select max(w.window_end) from windows w
    )
    and not exists (
      select 1
      from psychology.professional_time_off t
      where t.organization_id = p_organization_id
        and t.clinic_id = p_clinic_id
        and t.professional_id = p_professional_id
        and t.status = 'active'
        and p_local_date between t.starts_on and t.ends_on
        and (
          t.all_day
          or tstzrange(
               (p_local_date + t.starts_at_local) at time zone v_timezone,
               (p_local_date + t.ends_at_local) at time zone v_timezone,
               '[)'
             ) && tstzrange(c.starts_at, c.starts_at + make_interval(mins => v_duration), '[)')
        )
    )
    and not exists (
      select 1
      from psychology.appointments a
      where a.organization_id = p_organization_id
        and a.clinic_id = p_clinic_id
        and a.professional_id = p_professional_id
        and a.status in ('requested','scheduled','confirmed','checked_in','in_progress')
        and tstzrange(a.starts_at, a.ends_at, '[)')
            && tstzrange(c.starts_at, c.starts_at + make_interval(mins => v_duration), '[)')
    )
    and (
      v_master_patient_id is null
      or not exists (
        select 1
        from psychology.appointments a
        where a.organization_id = p_organization_id
          and a.master_patient_id = v_master_patient_id
          and a.status in ('requested','scheduled','confirmed','checked_in','in_progress')
          and tstzrange(a.starts_at, a.ends_at, '[)')
              && tstzrange(c.starts_at, c.starts_at + make_interval(mins => v_duration), '[)')
      )
    )
  order by c.starts_at;
end;
$$;

revoke all on function psychology.get_available_slots(uuid,uuid,uuid,uuid,date,uuid) from public, anon;
grant execute on function psychology.get_available_slots(uuid,uuid,uuid,uuid,date,uuid) to authenticated;

create or replace function psychology.validate_appointment_availability()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, psychology
as $$
declare
  v_timezone text;
  v_duration integer;
  v_local_start timestamp;
  v_local_date date;
  v_weekday integer;
  v_has_schedule boolean;
begin
  if new.status not in ('requested','scheduled','confirmed','checked_in','in_progress') then
    return new;
  end if;

  select c.timezone, s.duration_minutes
    into v_timezone, v_duration
  from psychology.clinics c
  join psychology.services s
    on s.id = new.service_id
   and s.organization_id = new.organization_id
   and s.clinic_id = new.clinic_id
   and s.status = 'active'
  where c.id = new.clinic_id
    and c.organization_id = new.organization_id
    and c.status = 'active';

  if not found then
    raise exception 'Appointment requires an active clinic and service'
      using errcode = '23514';
  end if;

  v_local_start := new.starts_at at time zone v_timezone;
  v_local_date := v_local_start::date;
  v_weekday := extract(dow from v_local_start)::integer;

  perform pg_advisory_xact_lock(hashtextextended(
    'availability:' || new.organization_id::text || ':' ||
    new.clinic_id::text || ':' || new.professional_id::text || ':' ||
    v_weekday::text, 0
  ));

  select exists (
    select 1
    from psychology.professional_availability a
    where a.organization_id = new.organization_id
      and a.clinic_id = new.clinic_id
      and a.professional_id = new.professional_id
      and a.weekday = v_weekday
      and a.status = 'active'
      and v_local_date >= a.valid_from
      and (a.valid_until is null or v_local_date <= a.valid_until)
  ) into v_has_schedule;

  -- Gradual activation: legacy appointments remain valid until a weekly schedule
  -- is explicitly published for this professional, clinic and weekday.
  if not v_has_schedule then
    return new;
  end if;

  if extract(epoch from (new.ends_at - new.starts_at)) <> v_duration * 60 then
    raise exception 'Appointment duration must match the selected service (% minutes)', v_duration
      using errcode = '23514';
  end if;

  if not exists (
    select 1
    from psychology.professionals p
    join psychology.professional_clinics pc
      on pc.professional_id = p.id
     and pc.organization_id = p.organization_id
     and pc.clinic_id = new.clinic_id
     and pc.status = 'active'
    join psychology.professional_services ps
      on ps.professional_id = p.id
     and ps.organization_id = p.organization_id
     and ps.clinic_id = new.clinic_id
     and ps.service_id = new.service_id
     and ps.status = 'active'
    where p.id = new.professional_id
      and p.organization_id = new.organization_id
      and p.status = 'active'
  ) then
    raise exception 'Professional is not active or not assigned to this clinic and service'
      using errcode = '23514';
  end if;

  if not exists (
    select 1
    from psychology.professional_availability a
    where a.organization_id = new.organization_id
      and a.clinic_id = new.clinic_id
      and a.professional_id = new.professional_id
      and a.weekday = v_weekday
      and a.status = 'active'
      and v_local_date >= a.valid_from
      and (a.valid_until is null or v_local_date <= a.valid_until)
      and (v_local_start::time) >= a.starts_at_local
      and ((v_local_start + make_interval(mins => v_duration))::time) <= a.ends_at_local
  ) then
    raise exception 'Appointment is outside the professional weekly availability'
      using errcode = '23514';
  end if;

  if exists (
    select 1
    from psychology.professional_time_off t
    where t.organization_id = new.organization_id
      and t.clinic_id = new.clinic_id
      and t.professional_id = new.professional_id
      and t.status = 'active'
      and v_local_date between t.starts_on and t.ends_on
      and (
        t.all_day
        or tstzrange(
          (v_local_date + t.starts_at_local) at time zone v_timezone,
          (v_local_date + t.ends_at_local) at time zone v_timezone,
          '[)'
        ) && tstzrange(new.starts_at, new.ends_at, '[)')
      )
  ) then
    raise exception 'Professional is unavailable during the requested time'
      using errcode = '23P01';
  end if;

  return new;
end;
$$;

revoke all on function psychology.validate_appointment_availability() from public, anon, authenticated;

drop trigger if exists y_appointments_validate_availability on psychology.appointments;
create trigger y_appointments_validate_availability
before insert or update of organization_id, clinic_id, professional_id, service_id, starts_at, ends_at, status
on psychology.appointments
for each row execute function psychology.validate_appointment_availability();

create or replace function psychology.prevent_appointment_overlap()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, psychology
as $$
declare
  v_lock_a bigint;
  v_lock_b bigint;
begin
  if new.status in ('cancelled','no_show','completed') then
    return new;
  end if;

  if new.professional_id is not null then
    v_lock_a := hashtextextended('professional:' || new.professional_id::text, 0);
  else
    v_lock_a := hashtextextended('organization:' || new.organization_id::text, 0);
  end if;
  v_lock_b := hashtextextended('patient:' || new.master_patient_id::text, 0);

  if v_lock_a <= v_lock_b then
    perform pg_advisory_xact_lock(v_lock_a);
    perform pg_advisory_xact_lock(v_lock_b);
  else
    perform pg_advisory_xact_lock(v_lock_b);
    perform pg_advisory_xact_lock(v_lock_a);
  end if;

  if exists (
    select 1
    from psychology.appointments a
    where a.organization_id = new.organization_id
      and a.id is distinct from new.id
      and a.status in ('requested','scheduled','confirmed','checked_in','in_progress')
      and tstzrange(a.starts_at, a.ends_at, '[)') &&
          tstzrange(new.starts_at, new.ends_at, '[)')
      and (
        a.master_patient_id = new.master_patient_id
        or (
          new.professional_id is not null
          and a.professional_id = new.professional_id
        )
      )
  ) then
    raise exception 'Appointment overlaps an existing appointment for this patient or professional'
      using errcode = '23P01';
  end if;

  return new;
end;
$$;
revoke all on function psychology.prevent_appointment_overlap() from public, anon, authenticated;
