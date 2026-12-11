-- Idempotent correction/verification of the password rotation status RPC.
CREATE OR REPLACE FUNCTION core.get_my_password_security_status()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_user_id uuid := auth.uid();
  v_created_at timestamptz;
  v_last_password_change timestamptz;
  v_max_age_days integer := 180;
  v_notify_days integer[] := array[14,7,3,1]::integer[];
  v_due_at timestamptz;
  v_days_remaining integer;
  v_source text := 'account_created_at_fallback';
  v_status text;
begin
  if v_user_id is null then
    raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000';
  end if;
  select u.created_at into v_created_at from auth.users u where u.id=v_user_id and u.deleted_at is null;
  if v_created_at is null then raise exception 'AUTH_USER_NOT_FOUND' using errcode='P0002'; end if;
  select coalesce(min(p.max_age_days),180) into v_max_age_days
    from core.organization_memberships m
    join core.roles r on r.id=m.role_id
    join core.password_policy_catalog p on p.role_key=r.role_key and p.enabled
   where m.user_id=v_user_id and m.membership_status='active';
  select max(a.created_at) into v_last_password_change
    from auth.audit_log_entries a
   where coalesce(a.payload->>'action',a.payload->>'event')='user_updated_password'
     and coalesce(a.payload->>'user_id',a.payload->>'actor_id')=v_user_id::text;
  if v_last_password_change is not null then v_source := 'supabase_auth_audit_log';
  else v_last_password_change := v_created_at; end if;
  v_due_at := v_last_password_change + make_interval(days=>v_max_age_days);
  v_days_remaining := ceil(extract(epoch from (v_due_at-now()))/86400.0)::integer;
  if v_days_remaining <= 0 then v_status := 'expired';
  elsif exists (select 1 from unnest(v_notify_days) d where v_days_remaining <= d) then v_status := 'due_soon';
  else v_status := 'current'; end if;
  return jsonb_build_object('status',v_status,'password_update_required',v_status='expired',
    'max_age_days',v_max_age_days,'last_password_change_at',v_last_password_change,
    'password_due_at',v_due_at,'days_remaining',v_days_remaining,
    'notification_days',to_jsonb(v_notify_days),'date_source',v_source,
    'reauthentication_required_for_change',true);
end;
$function$
;
revoke all on function core.get_my_password_security_status() from public,anon;
grant execute on function core.get_my_password_security_status() to authenticated;
