-- NOVA HOSPITAL ERP: enforce password rotation at the RLS table boundary.
-- The status is read from the authoritative database function so this gate
-- does not depend on the Custom Access Token Hook being enabled in Auth settings.

create or replace function core.password_rotation_access_allowed()
returns boolean
language sql
stable
security invoker
set search_path = ''
as $function$
  select coalesce(
    (select (core.get_my_password_security_status()->>'password_update_required')::boolean),
    false
  ) = false
$function$;

revoke all on function core.password_rotation_access_allowed() from public, anon;
grant execute on function core.password_rotation_access_allowed() to authenticated;

comment on function core.password_rotation_access_allowed() is
'Restrictive RLS gate: allows normal access only while the authenticated user password is current. Uses the authoritative self-status function and does not depend on JWT hook activation.';

do $migration$
declare
  t record;
  v_count integer := 0;
begin
  for t in
    select n.nspname as schema_name, c.relname as table_name
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where c.relkind = 'r'
      and c.relrowsecurity
      and n.nspname not in (
        'pg_catalog','information_schema','auth','storage','realtime',
        'vault','extensions','graphql','graphql_public','net'
      )
    order by n.nspname, c.relname
  loop
    if not exists (
      select 1 from pg_policies p
      where p.schemaname = t.schema_name
        and p.tablename = t.table_name
        and p.policyname = 'nova_password_rotation_gate'
    ) then
      execute format(
        'create policy %I on %I.%I as restrictive for all to authenticated using (core.password_rotation_access_allowed()) with check (core.password_rotation_access_allowed())',
        'nova_password_rotation_gate', t.schema_name, t.table_name
      );
      v_count := v_count + 1;
    end if;
  end loop;
  raise notice 'Password rotation restrictive policies created: %', v_count;
end
$migration$;
