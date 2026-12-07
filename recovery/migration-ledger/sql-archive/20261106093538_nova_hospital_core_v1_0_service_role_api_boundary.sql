
begin;
create schema if not exists api;
revoke all on schema api from public, anon, authenticated;
grant usage on schema api to authenticated, service_role;

grant all privileges on all tables in schema core to service_role;
grant all privileges on all tables in schema audit to service_role;
alter default privileges for role postgres in schema core grant all privileges on tables to service_role;
alter default privileges for role postgres in schema audit grant all privileges on tables to service_role;

commit;
