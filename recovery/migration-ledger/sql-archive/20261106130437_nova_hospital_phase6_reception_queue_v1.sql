
begin;
insert into core.permissions(permission_code, description, domain)
values
 ('reception.queue.read','Consultar a fila de recepção sem acesso a notas clínicas','reception'),
 ('reception.queue.manage','Registar chegada e gerir estados operacionais da fila de recepção','reception')
on conflict (permission_code) do nothing;

create table if not exists patient.reception_visits (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id),
  clinic_id uuid not null,
  appointment_id uuid not null,
  patient_id uuid not null,
  accompanying_guardian_link_id uuid null,
  queue_status text not null default 'waiting'
    check (queue_status in ('waiting','triaged','ready','with_professional','completed','cancelled')),
  arrived_at timestamptz not null default now(),
  triaged_at timestamptz null,
  called_at timestamptz null,
  completed_at timestamptz null,
  reception_note text null,
  created_by uuid null references auth.users(id),
  updated_by uuid null references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint reception_visits_id_org_uq unique (id, organization_id),
  constraint reception_visits_appointment_org_uq unique (appointment_id, organization_id),
  constraint reception_visits_clinic_org_fk foreign key (clinic_id, organization_id)
    references psychology.clinics(id, organization_id),
  constraint reception_visits_appointment_org_fk foreign key (appointment_id, organization_id)
    references psychology.appointments(id, organization_id),
  constraint reception_visits_patient_org_fk foreign key (patient_id, organization_id)
    references patient.records(id, organization_id),
  constraint reception_visits_guardian_link_org_fk foreign key (accompanying_guardian_link_id, organization_id)
    references patient.guardian_patient_links(id, organization_id),
  constraint reception_visits_note_length_ck check (reception_note is null or length(reception_note) <= 1000)
);

create index if not exists reception_visits_queue_idx
  on patient.reception_visits(organization_id, clinic_id, queue_status, arrived_at desc);
create index if not exists reception_visits_patient_idx
  on patient.reception_visits(organization_id, patient_id, arrived_at desc);

create table if not exists patient.reception_visit_events (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id),
  reception_visit_id uuid not null,
  event_type text not null check (event_type in ('arrived','triaged','ready','called','completed','cancelled','note_updated')),
  old_status text null,
  new_status text null,
  actor_user_id uuid null references auth.users(id),
  metadata jsonb not null default '{}'::jsonb,
  occurred_at timestamptz not null default now(),
  constraint reception_visit_events_visit_org_fk foreign key (reception_visit_id, organization_id)
    references patient.reception_visits(id, organization_id)
);
create index if not exists reception_visit_events_visit_idx
  on patient.reception_visit_events(organization_id, reception_visit_id, occurred_at);

alter table patient.reception_visits enable row level security;
alter table patient.reception_visits force row level security;
alter table patient.reception_visit_events enable row level security;
alter table patient.reception_visit_events force row level security;
drop policy if exists reception_visits_service_role_only on patient.reception_visits;
create policy reception_visits_service_role_only on patient.reception_visits
  for all to service_role using (true) with check (true);
drop policy if exists reception_visit_events_service_role_only on patient.reception_visit_events;
create policy reception_visit_events_service_role_only on patient.reception_visit_events
  for all to service_role using (true) with check (true);
revoke all on patient.reception_visits, patient.reception_visit_events from public, anon, authenticated;
grant all on patient.reception_visits, patient.reception_visit_events to service_role;

create or replace function patient.register_reception_arrival(
  p_appointment_id uuid, p_guardian_link_id uuid default null, p_reception_note text default null
) returns uuid language plpgsql security definer
set search_path = pg_catalog, auth, core, patient, psychology
as $$
declare v_appt psychology.appointments%rowtype; v_visit_id uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required' using errcode = '28000'; end if;
  if p_reception_note is not null and length(p_reception_note) > 1000 then
    raise exception 'Reception note exceeds 1000 characters' using errcode = '22001';
  end if;
  select * into v_appt from psychology.appointments where id = p_appointment_id for update;
  if not found then raise exception 'Appointment not found' using errcode = 'P0002'; end if;
  if not core.has_org_permission(v_appt.organization_id, 'reception.queue.manage') then
    raise exception 'Reception queue permission required' using errcode = '42501';
  end if;
  if v_appt.master_patient_id is null then
    raise exception 'Appointment is not linked to the central patient registry' using errcode = '23514';
  end if;
  if v_appt.status not in ('scheduled','confirmed','checked_in') then
    raise exception 'Appointment status does not allow reception arrival' using errcode = '23514';
  end if;
  if p_guardian_link_id is not null and not exists (
    select 1 from patient.guardian_patient_links gl
    where gl.id = p_guardian_link_id and gl.organization_id = v_appt.organization_id
      and gl.patient_id = v_appt.master_patient_id and gl.status = 'active'
  ) then raise exception 'Guardian link is not active for this patient' using errcode = '23514'; end if;

  select id into v_visit_id from patient.reception_visits
  where appointment_id = v_appt.id and organization_id = v_appt.organization_id for update;
  if v_visit_id is not null then return v_visit_id; end if;

  insert into patient.reception_visits(
    organization_id, clinic_id, appointment_id, patient_id, accompanying_guardian_link_id,
    reception_note, created_by, updated_by
  ) values (
    v_appt.organization_id, v_appt.clinic_id, v_appt.id, v_appt.master_patient_id,
    p_guardian_link_id, nullif(btrim(p_reception_note), ''), auth.uid(), auth.uid()
  ) returning id into v_visit_id;

  if v_appt.status in ('scheduled','confirmed') then
    update psychology.appointments set status = 'checked_in', updated_at = now() where id = v_appt.id;
  end if;
  insert into patient.reception_visit_events(
    organization_id, reception_visit_id, event_type, new_status, actor_user_id
  ) values (v_appt.organization_id, v_visit_id, 'arrived', 'waiting', auth.uid());
  return v_visit_id;
end;
$$;

create or replace function patient.update_reception_visit_status(
  p_reception_visit_id uuid, p_new_status text, p_reception_note text default null
) returns uuid language plpgsql security definer
set search_path = pg_catalog, auth, core, patient
as $$
declare v_visit patient.reception_visits%rowtype; v_event text;
begin
  if auth.uid() is null then raise exception 'Authentication required' using errcode = '28000'; end if;
  if p_new_status not in ('triaged','ready','with_professional','completed','cancelled') then
    raise exception 'Invalid reception queue status' using errcode = '22023';
  end if;
  if p_reception_note is not null and length(p_reception_note) > 1000 then
    raise exception 'Reception note exceeds 1000 characters' using errcode = '22001';
  end if;
  select * into v_visit from patient.reception_visits where id = p_reception_visit_id for update;
  if not found then raise exception 'Reception visit not found' using errcode = 'P0002'; end if;
  if not core.has_org_permission(v_visit.organization_id, 'reception.queue.manage') then
    raise exception 'Reception queue permission required' using errcode = '42501';
  end if;
  if v_visit.queue_status in ('completed','cancelled') then
    raise exception 'Reception visit is already closed' using errcode = '23514';
  end if;
  if p_new_status = v_visit.queue_status then return v_visit.id; end if;
  if p_new_status = 'triaged' and v_visit.queue_status <> 'waiting' then
    raise exception 'Only waiting visits can be triaged' using errcode = '23514';
  elsif p_new_status = 'ready' and v_visit.queue_status not in ('waiting','triaged') then
    raise exception 'Visit cannot move to ready from current status' using errcode = '23514';
  elsif p_new_status = 'with_professional' and v_visit.queue_status <> 'ready' then
    raise exception 'Only ready visits can be called to a professional' using errcode = '23514';
  elsif p_new_status = 'completed' and v_visit.queue_status <> 'with_professional' then
    raise exception 'Only visits with a professional can be completed' using errcode = '23514';
  end if;
  update patient.reception_visits set queue_status = p_new_status,
    triaged_at = case when p_new_status = 'triaged' then now() else triaged_at end,
    called_at = case when p_new_status = 'with_professional' then now() else called_at end,
    completed_at = case when p_new_status = 'completed' then now() else completed_at end,
    reception_note = coalesce(nullif(btrim(p_reception_note),''), reception_note),
    updated_by = auth.uid(), updated_at = now()
  where id = v_visit.id;
  v_event := case p_new_status when 'triaged' then 'triaged' when 'ready' then 'ready'
    when 'with_professional' then 'called' when 'completed' then 'completed' else 'cancelled' end;
  insert into patient.reception_visit_events(
    organization_id, reception_visit_id, event_type, old_status, new_status, actor_user_id
  ) values (v_visit.organization_id, v_visit.id, v_event, v_visit.queue_status, p_new_status, auth.uid());
  return v_visit.id;
end;
$$;

create or replace function patient.get_reception_queue(
  p_clinic_id uuid, p_from timestamptz default date_trunc('day', now()),
  p_to timestamptz default date_trunc('day', now()) + interval '1 day'
) returns table (
  reception_visit_id uuid, appointment_id uuid, patient_id uuid, patient_number text,
  patient_display_name text, appointment_starts_at timestamptz, appointment_kind text,
  queue_status text, arrived_at timestamptz, accompanying_guardian_link_id uuid, reception_note text
) language plpgsql security definer
set search_path = pg_catalog, auth, core, patient, psychology
as $$
declare v_org_id uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required' using errcode = '28000'; end if;
  if p_from is null or p_to is null or p_to <= p_from or p_to - p_from > interval '7 days' then
    raise exception 'Invalid reception queue date range (maximum 7 days)' using errcode = '22023';
  end if;
  select c.organization_id into v_org_id from psychology.clinics c
  where c.id = p_clinic_id and c.status = 'active';
  if v_org_id is null then raise exception 'Active clinic not found' using errcode = 'P0002'; end if;
  if not core.has_org_permission(v_org_id, 'reception.queue.read')
     and not core.has_org_permission(v_org_id, 'reception.queue.manage') then
    raise exception 'Reception queue read permission required' using errcode = '42501';
  end if;
  return query
  select rv.id, rv.appointment_id, rv.patient_id, pr.patient_number,
    coalesce(pr.preferred_name, pr.full_name), a.starts_at, a.appointment_kind,
    rv.queue_status, rv.arrived_at, rv.accompanying_guardian_link_id, rv.reception_note
  from patient.reception_visits rv
  join patient.records pr on pr.id = rv.patient_id and pr.organization_id = rv.organization_id
  join psychology.appointments a on a.id = rv.appointment_id and a.organization_id = rv.organization_id
  where rv.organization_id = v_org_id and rv.clinic_id = p_clinic_id
    and rv.arrived_at >= p_from and rv.arrived_at < p_to
  order by case rv.queue_status when 'waiting' then 1 when 'triaged' then 2
    when 'ready' then 3 when 'with_professional' then 4 when 'completed' then 5 else 6 end,
    rv.arrived_at;
end;
$$;

revoke all on function patient.register_reception_arrival(uuid,uuid,text) from public, anon;
revoke all on function patient.update_reception_visit_status(uuid,text,text) from public, anon;
revoke all on function patient.get_reception_queue(uuid,timestamptz,timestamptz) from public, anon;
grant execute on function patient.register_reception_arrival(uuid,uuid,text) to authenticated, service_role;
grant execute on function patient.update_reception_visit_status(uuid,text,text) to authenticated, service_role;
grant execute on function patient.get_reception_queue(uuid,timestamptz,timestamptz) to authenticated, service_role;
commit;
