create or replace function core.password_rotation_access_allowed()
returns boolean
language sql
stable
security invoker
set search_path=''
as $function$
  select coalesce((auth.jwt()->>'password_update_required')::boolean,false)=false
$function$;
revoke all on function core.password_rotation_access_allowed() from public,anon;
grant execute on function core.password_rotation_access_allowed() to authenticated;
comment on function core.password_rotation_access_allowed() is
'RLS helper for policies protecting institutional data: deny access when the signed JWT contains password_update_required=true. Add as a restrictive predicate to protected table policies; creating this helper alone does not change existing policies.';
