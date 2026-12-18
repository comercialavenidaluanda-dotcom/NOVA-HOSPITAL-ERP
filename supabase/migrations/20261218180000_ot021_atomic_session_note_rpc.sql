-- OT-021 — atomic session + clinical note creation.
-- Additive RPC; no table changes and no data migration.
create or replace function psychology.create_session_with_note(
 p_session_id uuid,
 p_organization_id uuid,
 p_patient_id uuid,
 p_clinic_id uuid,
 p_professional_id uuid,
 p_session_type text,
 p_started_at timestamptz,
 p_ended_at timestamptz,
 p_clinical_note text,
 p_interventions jsonb default '[]'::jsonb,
 p_response_to_intervention text default null,
 p_home_guidance text default null,
 p_next_steps text default null
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_uid uuid := (select auth.uid());
 v_session psychology.sessions%rowtype;
 v_note psychology.session_notes%rowtype;
begin
 if v_uid is null then
  raise exception 'Sessão autenticada obrigatória.' using errcode='42501';
 end if;
 if p_session_id is null or p_organization_id is null or p_patient_id is null
    or p_clinic_id is null or p_professional_id is null or p_started_at is null
    or p_session_type is null
    or nullif(btrim(coalesce(p_clinical_note,'')),'') is null
    or p_session_type not in ('individual','family','group','parent_guidance','multidisciplinary')
    or (p_ended_at is not null and p_ended_at<p_started_at)
    or jsonb_typeof(coalesce(p_interventions,'[]'::jsonb))<>'array' then
  raise exception 'Dados da sessão ou da nota clínica inválidos.' using errcode='22023';
 end if;
 if not core.has_org_permission(p_organization_id,'psychology.clinical.write')
    or not psychology.can_access_patient(p_organization_id,p_patient_id) then
  raise exception 'Sem autorização para registar a sessão deste utente.' using errcode='42501';
 end if;
 if not exists(
  select 1 from psychology.professionals pr
  join psychology.professional_clinics pc
    on pc.professional_id=pr.id and pc.organization_id=pr.organization_id
  where pr.id=p_professional_id and pr.organization_id=p_organization_id
    and pr.user_id=v_uid and pr.status='active'
    and pc.clinic_id=p_clinic_id and pc.status='active'
 ) then
  raise exception 'É necessário um profissional activo associado à clínica seleccionada.' using errcode='42501';
 end if;

 select * into v_session from psychology.sessions
 where id=p_session_id and organization_id=p_organization_id;
 if found then
  select * into v_note from psychology.session_notes
  where session_id=p_session_id and organization_id=p_organization_id;
  if v_note.id is null
     or v_session.created_by is distinct from v_uid
     or v_session.patient_id is distinct from p_patient_id
     or v_session.clinic_id is distinct from p_clinic_id
     or v_session.professional_id is distinct from p_professional_id
     or v_session.session_type is distinct from p_session_type
     or v_session.started_at is distinct from p_started_at
     or v_session.ended_at is distinct from p_ended_at
     or v_note.created_by is distinct from v_uid
     or v_note.clinical_note is distinct from btrim(p_clinical_note)
     or v_note.interventions is distinct from coalesce(p_interventions,'[]'::jsonb)
     or v_note.response_to_intervention is distinct from nullif(btrim(p_response_to_intervention),'')
     or v_note.home_guidance is distinct from nullif(btrim(p_home_guidance),'')
     or v_note.next_steps is distinct from nullif(btrim(p_next_steps),'') then
   raise exception 'A chave de sessão já foi utilizada com dados diferentes ou está incompleta.' using errcode='22023';
  end if;
  return jsonb_build_object('session_id',v_session.id,'note_id',v_note.id,'status','already_processed');
 end if;

 insert into psychology.sessions(
  id,organization_id,patient_id,clinic_id,professional_id,session_type,
  started_at,ended_at,status,created_by
 ) values (
  p_session_id,p_organization_id,p_patient_id,p_clinic_id,p_professional_id,p_session_type,
  p_started_at,p_ended_at,case when p_ended_at is null then 'in_progress' else 'completed' end,v_uid
 ) returning * into v_session;

 insert into psychology.session_notes(
  organization_id,session_id,patient_id,author_professional_id,clinical_note,
  interventions,response_to_intervention,home_guidance,next_steps,
  confidentiality_level,created_by
 ) values (
  p_organization_id,v_session.id,p_patient_id,p_professional_id,btrim(p_clinical_note),
  coalesce(p_interventions,'[]'::jsonb),nullif(btrim(p_response_to_intervention),''),
  nullif(btrim(p_home_guidance),''),nullif(btrim(p_next_steps),''),
  'restricted',v_uid
 ) returning * into v_note;

 return jsonb_build_object('session_id',v_session.id,'note_id',v_note.id,'status','created');
end;
$function$;

revoke all on function psychology.create_session_with_note(uuid,uuid,uuid,uuid,uuid,text,timestamptz,timestamptz,text,jsonb,text,text,text) from public,anon;
grant execute on function psychology.create_session_with_note(uuid,uuid,uuid,uuid,uuid,text,timestamptz,timestamptz,text,jsonb,text,text,text) to authenticated;
comment on function psychology.create_session_with_note(uuid,uuid,uuid,uuid,uuid,text,timestamptz,timestamptz,text,jsonb,text,text,text) is
 'Creates one Psychology session and its restricted clinical note atomically; validates active professional, clinic association, patient scope, permission and idempotent request UUID. OT-021.';
