
create or replace function documents.assign_document_permission_to_role()
returns trigger language plpgsql security definer set search_path=''
as $$
declare v_permission text; v_permission_id uuid;
begin
 v_permission:=case
  when new.role_key in ('receptionist','psychology_receptionist') then 'documents.issue.reception'
  when new.role_key='physician' then 'documents.issue.clinical'
  when new.role_key='nurse' then 'documents.issue.nursing'
  when new.role_key='diagnostic_technician' then 'documents.issue.diagnostics'
  when new.role_key='pharmacist' then 'documents.issue.pharmacy'
  when new.role_key in ('psychologist','psychology_manager','behavioral_therapist','early_interventionist','occupational_therapist','psychopedagogue','speech_therapist') then 'documents.issue.psychology'
  when new.role_key in ('hospital_admin','institution_admin','group_owner') then 'documents.issue.admin'
  else null end;
 if v_permission is not null then
  select id into v_permission_id from core.permissions where permission_code=v_permission;
  if v_permission_id is not null then
   insert into core.role_permissions(role_id,permission_id) values(new.id,v_permission_id) on conflict do nothing;
  end if;
 end if;
 return new;
end;
$$;
drop trigger if exists trg_assign_document_permission_to_role on core.roles;
create trigger trg_assign_document_permission_to_role after insert on core.roles
for each row execute function documents.assign_document_permission_to_role();
