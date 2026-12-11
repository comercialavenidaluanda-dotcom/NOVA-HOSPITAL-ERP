-- NOVA HOSPITAL ERP: close SECURITY DEFINER RPC bypasses for password-expired users.
-- Keep each RPC's existing authorization and business logic; add the same rotation gate.

create or replace function public.api_accounting_sync_operational_sources(
  p_organization_id uuid,
  p_start_date date,
  p_end_date date
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if auth.uid() is null then
    raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000';
  end if;
  if not core.password_rotation_access_allowed() then
    raise exception 'PASSWORD_UPDATE_REQUIRED' using errcode='42501';
  end if;
  return accounting.sync_operational_sources_internal(p_organization_id,p_start_date,p_end_date);
end;
$function$;

do $migration$
declare
  v_name text;
  v_def text;
  v_new text;
  v_names text[] := array[
    'api_can_manage_patient_allergies',
    'api_get_issued_document_pdf',
    'api_list_accessible_issued_documents_with_pdf',
    'api_pharmacy_create_transfer',
    'api_pharmacy_dispatch_transfer',
    'api_pharmacy_list_transfers',
    'api_pharmacy_receive_transfer_item'
  ];
begin
  foreach v_name in array v_names loop
    select pg_get_functiondef(p.oid)
      into v_def
    from pg_proc p
    join pg_namespace n on n.oid=p.pronamespace
    where n.nspname='public'
      and p.proname=v_name
      and p.prosecdef
    order by p.oid
    limit 1;

    if v_def is null then
      raise exception 'Expected SECURITY DEFINER function public.% was not found', v_name;
    end if;

    v_new := replace(
      v_def,
      E'\nbegin\n',
      E'\nbegin\n  if not core.password_rotation_access_allowed() then raise exception ''PASSWORD_UPDATE_REQUIRED'' using errcode=''42501''; end if;\n'
    );
    if v_new=v_def then
      v_new := replace(
        v_def,
        E'\nBEGIN\n',
        E'\nBEGIN\n  if not core.password_rotation_access_allowed() then raise exception ''PASSWORD_UPDATE_REQUIRED'' using errcode=''42501''; end if;\n'
      );
    end if;

    if v_new=v_def then
      raise exception 'Could not safely add password rotation guard to public.%', v_name;
    end if;

    execute v_new;
  end loop;
end
$migration$;
