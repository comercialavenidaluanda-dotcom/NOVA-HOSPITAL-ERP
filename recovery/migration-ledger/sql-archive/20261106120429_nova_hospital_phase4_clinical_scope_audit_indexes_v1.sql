
begin;

create index if not exists clinical_encounters_clinic_org_fk_idx
  on clinical.encounters(clinic_id,organization_id);

create index if not exists clinical_encounters_clinic_scope_fk_idx
  on clinical.encounters(clinic_id,organization_id,facility_id,department_id);

create index if not exists psychology_professionals_hospital_professional_org_fk_idx
  on psychology.professionals(hospital_professional_id,organization_id);

create or replace function clinical.write_audit_event()
returns trigger
language plpgsql
security definer
set search_path=pg_catalog,audit,auth
as $function$
declare
  v_row jsonb;
  v_org uuid;
  v_facility uuid;
  v_id uuid;
  v_clinic uuid;
begin
  v_row:=to_jsonb(new);
  v_org:=nullif(v_row->>'organization_id','')::uuid;
  v_facility:=nullif(v_row->>'facility_id','')::uuid;
  v_id:=nullif(v_row->>'id','')::uuid;
  v_clinic:=nullif(v_row->>'clinic_id','')::uuid;

  insert into audit.audit_events
    (organization_id,facility_id,actor_user_id,event_type,action,resource_type,resource_id,metadata)
  values
    (v_org,v_facility,auth.uid(),'clinical',lower(tg_op),tg_table_schema||'.'||tg_table_name,v_id,
     jsonb_build_object('source','database_trigger','table',tg_table_name,'clinic_id',v_clinic));

  return new;
end;
$function$;

revoke all on function clinical.write_audit_event() from public,anon,authenticated;

commit;
