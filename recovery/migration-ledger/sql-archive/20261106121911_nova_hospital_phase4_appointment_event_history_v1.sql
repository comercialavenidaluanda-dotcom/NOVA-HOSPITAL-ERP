
create table if not exists psychology.appointment_events (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id) on delete restrict,
  appointment_id uuid not null,
  patient_id uuid not null,
  event_type text not null check (event_type in ('created','rescheduled','status_changed','professional_reassigned')),
  old_values jsonb,
  new_values jsonb not null default '{}'::jsonb,
  actor_user_id uuid references auth.users(id) on delete set null,
  occurred_at timestamptz not null default now(),
  constraint appointment_events_appointment_org_fk
    foreign key (appointment_id, organization_id)
    references psychology.appointments(id, organization_id) on delete restrict
);

create index if not exists appointment_events_org_appointment_time_idx
  on psychology.appointment_events (organization_id, appointment_id, occurred_at desc);

create index if not exists appointment_events_org_patient_time_idx
  on psychology.appointment_events (organization_id, patient_id, occurred_at desc);

alter table psychology.appointment_events enable row level security;
alter table psychology.appointment_events force row level security;

drop policy if exists appointment_events_read on psychology.appointment_events;
create policy appointment_events_read
on psychology.appointment_events
for select to authenticated
using (
  core.has_org_permission(organization_id, 'psychology.schedule.manage')
  or (
    core.has_org_permission(organization_id, 'psychology.schedule.read')
    and psychology.can_access_patient(organization_id, patient_id)
  )
);

revoke all on psychology.appointment_events from anon, authenticated;
grant select on psychology.appointment_events to authenticated;

create or replace function psychology.log_appointment_event()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, psychology, auth
as $function$
declare
  v_old jsonb;
  v_new jsonb;
  v_type text;
begin
  v_new := jsonb_build_object(
    'status', new.status,
    'starts_at', new.starts_at,
    'ends_at', new.ends_at,
    'professional_id', new.professional_id
  );

  if tg_op = 'INSERT' then
    v_type := 'created';
  else
    v_old := jsonb_build_object(
      'status', old.status,
      'starts_at', old.starts_at,
      'ends_at', old.ends_at,
      'professional_id', old.professional_id
    );

    if old.starts_at is distinct from new.starts_at
       or old.ends_at is distinct from new.ends_at then
      v_type := 'rescheduled';
    elsif old.professional_id is distinct from new.professional_id then
      v_type := 'professional_reassigned';
    elsif old.status is distinct from new.status then
      v_type := 'status_changed';
    else
      return new;
    end if;
  end if;

  insert into psychology.appointment_events (
    organization_id, appointment_id, patient_id, event_type,
    old_values, new_values, actor_user_id
  ) values (
    new.organization_id, new.id, new.patient_id, v_type,
    v_old, v_new, auth.uid()
  );

  return new;
end;
$function$;

revoke all on function psychology.log_appointment_event() from public, anon, authenticated;
drop trigger if exists appointments_event_log on psychology.appointments;
create trigger appointments_event_log
after insert or update of status, starts_at, ends_at, professional_id
on psychology.appointments
for each row execute function psychology.log_appointment_event();
