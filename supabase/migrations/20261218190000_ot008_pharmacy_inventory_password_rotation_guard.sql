-- OT-008 security hardening — close password-rotation bypass in Pharmacy inventory RPC wrappers.
-- These SECURITY DEFINER entry points bypass table RLS, so they must enforce the
-- same mandatory password-rotation gate as the other authenticated API wrappers.
create or replace function public.api_pharmacy_create_inventory_count(
 p_organization_id uuid,p_stock_location_id uuid,p_notes text default null
) returns jsonb
language plpgsql
security definer
set search_path=''
as $function$
begin
 if auth.uid() is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000'; end if;
 if not core.password_rotation_access_allowed() then raise exception 'PASSWORD_UPDATE_REQUIRED' using errcode='42501'; end if;
 return pharmacy.create_inventory_count(p_organization_id,p_stock_location_id,p_notes);
end;
$function$;

create or replace function public.api_pharmacy_finalize_inventory_count(
 p_organization_id uuid,p_inventory_count_id uuid
) returns jsonb
language plpgsql
security definer
set search_path=''
as $function$
begin
 if auth.uid() is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000'; end if;
 if not core.password_rotation_access_allowed() then raise exception 'PASSWORD_UPDATE_REQUIRED' using errcode='42501'; end if;
 return pharmacy.finalize_inventory_count(p_organization_id,p_inventory_count_id);
end;
$function$;

create or replace function public.api_pharmacy_get_inventory_count(
 p_organization_id uuid,p_inventory_count_id uuid
) returns jsonb
language plpgsql
security definer
set search_path=''
as $function$
begin
 if auth.uid() is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000'; end if;
 if not core.password_rotation_access_allowed() then raise exception 'PASSWORD_UPDATE_REQUIRED' using errcode='42501'; end if;
 return pharmacy.get_inventory_count(p_organization_id,p_inventory_count_id);
end;
$function$;

create or replace function public.api_pharmacy_record_inventory_count_item(
 p_organization_id uuid,p_inventory_count_id uuid,p_item_id uuid,p_counted_quantity numeric
) returns jsonb
language plpgsql
security definer
set search_path=''
as $function$
begin
 if auth.uid() is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000'; end if;
 if not core.password_rotation_access_allowed() then raise exception 'PASSWORD_UPDATE_REQUIRED' using errcode='42501'; end if;
 return pharmacy.record_inventory_count_item(p_organization_id,p_inventory_count_id,p_item_id,p_counted_quantity);
end;
$function$;

revoke all on function public.api_pharmacy_create_inventory_count(uuid,uuid,text) from public,anon;
revoke all on function public.api_pharmacy_finalize_inventory_count(uuid,uuid) from public,anon;
revoke all on function public.api_pharmacy_get_inventory_count(uuid,uuid) from public,anon;
revoke all on function public.api_pharmacy_record_inventory_count_item(uuid,uuid,uuid,numeric) from public,anon;
grant execute on function public.api_pharmacy_create_inventory_count(uuid,uuid,text) to authenticated;
grant execute on function public.api_pharmacy_finalize_inventory_count(uuid,uuid) to authenticated;
grant execute on function public.api_pharmacy_get_inventory_count(uuid,uuid) to authenticated;
grant execute on function public.api_pharmacy_record_inventory_count_item(uuid,uuid,uuid,numeric) to authenticated;

comment on function public.api_pharmacy_create_inventory_count(uuid,uuid,text) is 'Authenticated Pharmacy inventory count entry point; enforces mandatory password rotation before delegating.';
comment on function public.api_pharmacy_finalize_inventory_count(uuid,uuid) is 'Authenticated Pharmacy inventory finalization entry point; enforces mandatory password rotation before delegating.';
comment on function public.api_pharmacy_get_inventory_count(uuid,uuid) is 'Authenticated Pharmacy inventory read entry point; enforces mandatory password rotation before delegating.';
comment on function public.api_pharmacy_record_inventory_count_item(uuid,uuid,uuid,numeric) is 'Authenticated Pharmacy inventory line entry point; enforces mandatory password rotation before delegating.';
