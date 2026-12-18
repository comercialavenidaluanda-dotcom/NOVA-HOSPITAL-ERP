-- OT-032: expose the existing psychology schema through PostgREST.
-- This is additive; it preserves all previously exposed schemas and grants.
ALTER ROLE authenticator SET pgrst.db_schemas = 'public,graphql_public,storage,clinical,core,documents,fiscal,hospital,patient,pharmacy,psychology';
NOTIFY pgrst, 'reload config';
