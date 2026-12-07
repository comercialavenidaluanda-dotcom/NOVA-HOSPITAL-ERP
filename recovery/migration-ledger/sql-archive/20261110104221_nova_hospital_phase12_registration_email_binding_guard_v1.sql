
revoke all on function core.register_organization_account(jsonb) from public, anon, authenticated;

create or replace function core.register_organization_account_verified(p_registration jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user_id uuid := auth.uid();
  v_auth_email text;
  v_email_confirmed_at timestamptz;
begin
  if v_user_id is null then
    raise exception 'Authentication required';
  end if;

  select u.email, u.email_confirmed_at
    into v_auth_email, v_email_confirmed_at
  from auth.users u
  where u.id = v_user_id
    and u.deleted_at is null;

  if v_auth_email is null or v_email_confirmed_at is null then
    raise exception 'Email verification required before institutional registration';
  end if;

  if lower(nullif(btrim(p_registration->>'administrator_email'), ''))
       is distinct from lower(v_auth_email) then
    raise exception 'The registration email must match the authenticated account';
  end if;

  return core.register_organization_account(p_registration);
end;
$function$;

revoke all on function core.register_organization_account_verified(jsonb) from public, anon;
grant execute on function core.register_organization_account_verified(jsonb) to authenticated;

create or replace function public.register_organization_account(p_registration jsonb)
returns jsonb
language sql
security invoker
set search_path = ''
as $function$
  select core.register_organization_account_verified(p_registration);
$function$;

revoke all on function public.register_organization_account(jsonb) from public, anon;
grant execute on function public.register_organization_account(jsonb) to authenticated;
