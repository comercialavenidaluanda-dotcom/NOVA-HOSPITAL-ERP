ALTER ROLE authenticator SET pgrst.db_schemas = 'public,graphql_public,storage,clinical,core,documents,fiscal,hospital,patient,pharmacy,psychology';
NOTIFY pgrst, 'reload config';