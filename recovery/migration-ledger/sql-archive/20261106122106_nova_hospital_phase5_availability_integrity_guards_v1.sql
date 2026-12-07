
create or replace function psychology.guard_professional_availability()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, psychology
as $function$
begin
  perform pg_advisory_xact_lock(
    hashtextextended(
      'availability:' || new.organization_id::text || ':' ||
      new.clinic_id::text || ':' || new.professional_id::text || ':' ||
      new.weekday::text, 0
    )
  );

  if not exists (
    select 1
    from psychology.professionals p
    join psychology.clinics c
      on c.id = new.clinic_id and c.organization_id = new.organization_id
    join psychology.professional_clinics pc
      on pc.professional_id = p.id
     and pc.clinic_id = c.id
     and pc.organization_id = new.organization_id
     and pc.status = 'active'
    where p.id = new.professional_id
      and p.organization_id = new.organization_id
      and p.status = 'active'
      and c.status = 'active'
  ) then
    raise exception 'Professional must be active and assigned to an active clinic before availability can be published'
      using errcode = '23514';
  end if;

  if new.status = 'active' and exists (
    select 1
    from psychology.professional_availability a
    where a.id is distinct from new.id
      and a.organization_id = new.organization_id
      and a.clinic_id = new.clinic_id
      and a.professional_id = new.professional_id
      and a.weekday = new.weekday
      and a.status = 'active'
      and daterange(a.valid_from, coalesce(a.valid_until + 1, 'infinity'::date), '[)')
          && daterange(new.valid_from, coalesce(new.valid_until + 1, 'infinity'::date), '[)')
      and tsrange(
        date '2000-01-03' + a.starts_at_local,
        date '2000-01-03' + a.ends_at_local,
        '[)'
      ) && tsrange(
        date '2000-01-03' + new.starts_at_local,
        date '2000-01-03' + new.ends_at_local,
        '[)'
      )
  ) then
    raise exception 'Availability overlaps another active weekly time block'
      using errcode = '23P01';
  end if;

  new.updated_at := now();
  return new;
end;
$function$;

revoke all on function psychology.guard_professional_availability() from public, anon, authenticated;

drop trigger if exists professional_availability_guard on psychology.professional_availability;
create trigger professional_availability_guard
before insert or update on psychology.professional_availability
for each row execute function psychology.guard_professional_availability();

create or replace function psychology.guard_professional_time_off()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, psychology
as $function$
begin
  if not exists (
    select 1
    from psychology.professionals p
    join psychology.clinics c
      on c.id = new.clinic_id and c.organization_id = new.organization_id
    join psychology.professional_clinics pc
      on pc.professional_id = p.id
     and pc.clinic_id = c.id
     and pc.organization_id = new.organization_id
     and pc.status = 'active'
    where p.id = new.professional_id
      and p.organization_id = new.organization_id
      and p.status = 'active'
      and c.status = 'active'
  ) then
    raise exception 'Professional must be active and assigned to an active clinic before time off can be registered'
      using errcode = '23514';
  end if;

  new.updated_at := now();
  return new;
end;
$function$;

revoke all on function psychology.guard_professional_time_off() from public, anon, authenticated;

drop trigger if exists professional_time_off_guard on psychology.professional_time_off;
create trigger professional_time_off_guard
before insert or update on psychology.professional_time_off
for each row execute function psychology.guard_professional_time_off();
