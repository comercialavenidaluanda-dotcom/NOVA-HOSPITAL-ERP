-- Audit password changes without retaining password hashes and attach password status to issued JWTs.
create table if not exists audit.password_change_events (
 id bigint generated always as identity primary key,
 user_id uuid not null references auth.users(id) on delete cascade,
 changed_at timestamptz not null default now(),
 event_source text not null default 'auth.users.encrypted_password_update'
);
create index if not exists password_change_events_user_changed_idx on audit.password_change_events(user_id,changed_at desc);
alter table audit.password_change_events enable row level security;
alter table audit.password_change_events force row level security;
revoke all on table audit.password_change_events from public,anon,authenticated,supabase_auth_admin;
CREATE OR REPLACE FUNCTION audit.capture_password_change_event()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if old.encrypted_password is distinct from new.encrypted_password
     and coalesce(new.encrypted_password,'')<>'' then
    insert into audit.password_change_events(user_id,changed_at)
    values(new.id,coalesce(new.updated_at,now()));
  end if;
  return new;
end;
$function$
;
revoke all on function audit.capture_password_change_event() from public,anon,authenticated;
drop trigger if exists nova_capture_password_change_event on auth.users;
create trigger nova_capture_password_change_event after update of encrypted_password on auth.users for each row execute function audit.capture_password_change_event();
CREATE OR REPLACE FUNCTION core.get_password_rotation_status_for_user(p_user_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_created_at timestamptz;
  v_last_password_change timestamptz;
  v_max_age_days integer := 180;
  v_notify_days integer[] := array[14,7,3,1]::integer[];
  v_due_at timestamptz;
  v_days_remaining integer;
  v_source text := 'account_created_at_fallback';
  v_status text;
begin
  if p_user_id is null then raise exception 'USER_ID_REQUIRED' using errcode='22023'; end if;
  select u.created_at into v_created_at
    from auth.users u where u.id=p_user_id and u.deleted_at is null;
  if v_created_at is null then raise exception 'AUTH_USER_NOT_FOUND' using errcode='P0002'; end if;

  select coalesce(min(p.max_age_days),180) into v_max_age_days
    from core.organization_memberships m
    join core.roles r on r.id=m.role_id
    join core.password_policy_catalog p on p.role_key=r.role_key and p.enabled
   where m.user_id=p_user_id and m.membership_status='active';

  select max(e.changed_at) into v_last_password_change
    from audit.password_change_events e where e.user_id=p_user_id;
  if v_last_password_change is not null then
    v_source := 'password_hash_change_trigger';
  else
    select max(a.created_at) into v_last_password_change
      from auth.audit_log_entries a
     where coalesce(a.payload->>'action',a.payload->>'event')='user_updated_password'
       and coalesce(a.payload->>'user_id',a.payload->>'actor_id')=p_user_id::text;
    if v_last_password_change is not null then v_source := 'supabase_auth_audit_log';
    else v_last_password_change := v_created_at; end if;
  end if;

  v_due_at := v_last_password_change + make_interval(days=>v_max_age_days);
  v_days_remaining := ceil(extract(epoch from (v_due_at-now()))/86400.0)::integer;
  if v_days_remaining<=0 then v_status:='expired';
  elsif exists(select 1 from unnest(v_notify_days) d where v_days_remaining<=d) then v_status:='due_soon';
  else v_status:='current'; end if;

  return jsonb_build_object(
    'status',v_status,'password_update_required',v_status='expired',
    'max_age_days',v_max_age_days,'last_password_change_at',v_last_password_change,
    'password_due_at',v_due_at,'days_remaining',v_days_remaining,
    'notification_days',to_jsonb(v_notify_days),'date_source',v_source,
    'reauthentication_required_for_change',true
  );
end;
$function$
;
revoke all on function core.get_password_rotation_status_for_user(uuid) from public,anon,authenticated,supabase_auth_admin;
CREATE OR REPLACE FUNCTION core.get_my_password_security_status()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_user_id uuid := auth.uid();
begin
  if v_user_id is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000'; end if;
  return core.get_password_rotation_status_for_user(v_user_id);
end;
$function$
;
revoke all on function core.get_my_password_security_status() from public,anon;
grant execute on function core.get_my_password_security_status() to authenticated;
CREATE OR REPLACE FUNCTION public.nova_custom_access_token_hook(event jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_user_id uuid;
  v_status jsonb;
  v_claims jsonb;
begin
  v_user_id := (event->>'user_id')::uuid;
  v_status := core.get_password_rotation_status_for_user(v_user_id);
  v_claims := coalesce(event->'claims','{}'::jsonb);
  v_claims := jsonb_set(v_claims,'{password_update_required}',coalesce(v_status->'password_update_required','false'::jsonb),true);
  v_claims := jsonb_set(v_claims,'{password_rotation_status}',coalesce(v_status->'status','"unknown"'::jsonb),true);
  v_claims := jsonb_set(v_claims,'{password_days_remaining}',coalesce(v_status->'days_remaining','null'::jsonb),true);
  v_claims := jsonb_set(v_claims,'{password_due_at}',coalesce(v_status->'password_due_at','null'::jsonb),true);
  return jsonb_build_object('claims',v_claims);
exception when others then
  return jsonb_build_object('error',jsonb_build_object(
    'http_code',500,'message','Não foi possível validar a política de segurança da conta.'));
end;
$function$
;
revoke all on function public.nova_custom_access_token_hook(jsonb) from public,anon,authenticated;
grant usage on schema public to supabase_auth_admin;
grant execute on function public.nova_custom_access_token_hook(jsonb) to supabase_auth_admin;
