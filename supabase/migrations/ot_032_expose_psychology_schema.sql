-- OT-032: expose Psychology through PostgREST without hiding existing application schemas.
-- Preserve the complete live application schema surface and add psychology.
-- This migration is additive at the API configuration level; it does not alter tables or data.
ALTER ROLE authenticator SET pgrst.db_schemas = 'public,graphql_public,storage,accounting,api,audit,budget,clinical,core,diagnostics,documents,extensions,finance,fiscal,graphql,hospital,insurance,interop,patient,pharmacy,psychology';
NOTIFY pgrst, 'reload config';
