-- Grant authenticated callers access to the internal business-profile routines.
-- The routines enforce auth.uid() and organization.capacity permissions themselves.
grant execute on function core.save_organization_business_profile(uuid,text,text,text,text,text[],text,text,boolean) to authenticated;
grant execute on function core.get_organization_business_profile(uuid) to authenticated;
