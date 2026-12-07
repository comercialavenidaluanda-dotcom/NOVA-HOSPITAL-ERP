
create index if not exists psychology_appointments_professional_org_fk_idx on psychology.appointments(professional_id,organization_id);
create index if not exists psychology_assessments_professional_org_fk_idx on psychology.assessments(professional_id,organization_id);
create index if not exists psychology_care_plans_lead_professional_org_fk_idx on psychology.care_plans(lead_professional_id,organization_id);
create index if not exists psychology_sessions_professional_org_fk_idx on psychology.sessions(professional_id,organization_id);
create index if not exists psychology_session_notes_author_professional_org_fk_idx on psychology.session_notes(author_professional_id,organization_id);
create index if not exists psychology_patient_care_team_assigned_by_fk_idx on psychology.patient_care_team(assigned_by);
create index if not exists psychology_patient_care_team_clinic_org_fk_idx on psychology.patient_care_team(clinic_id,organization_id);
create index if not exists psychology_patient_care_team_patient_org_fk_idx on psychology.patient_care_team(patient_id,organization_id);
create index if not exists psychology_patient_care_team_professional_org_fk_idx on psychology.patient_care_team(professional_id,organization_id);
create index if not exists psychology_professional_clinics_assigned_by_fk_idx on psychology.professional_clinics(assigned_by);
create index if not exists psychology_professional_clinics_clinic_org_fk_idx on psychology.professional_clinics(clinic_id,organization_id);
create index if not exists psychology_professional_clinics_professional_org_fk_idx on psychology.professional_clinics(professional_id,organization_id);
create index if not exists psychology_professional_services_assigned_by_fk_idx on psychology.professional_services(assigned_by);
create index if not exists psychology_professional_services_clinic_org_fk_idx on psychology.professional_services(clinic_id,organization_id);
create index if not exists psychology_professional_services_professional_org_fk_idx on psychology.professional_services(professional_id,organization_id);
create index if not exists psychology_professional_services_service_org_fk_idx on psychology.professional_services(service_id,organization_id);
create index if not exists psychology_professionals_created_by_fk_idx on psychology.professionals(created_by);
create index if not exists psychology_professionals_specialty_fk_idx on psychology.professionals(specialty_id);
create index if not exists psychology_professionals_user_fk_idx on psychology.professionals(user_id);

create or replace function public.psychology_team_directory(p_user_id uuid,p_organization_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path=pg_catalog,public,core,psychology
as $$
declare result jsonb;
begin
 if not exists (
   select 1
   from core.organization_memberships m
   join core.user_profiles up on up.user_id=m.user_id and up.status='active'
   join core.role_permissions rp on rp.role_id=m.role_id
   join core.permissions perm on perm.id=rp.permission_id
   where m.user_id=p_user_id
     and m.organization_id=p_organization_id
     and m.membership_status='active'
     and perm.permission_code in ('psychology.team.read','psychology.team.manage')
 ) then
   raise exception 'NOT_AUTHORIZED' using errcode='42501';
 end if;

 select jsonb_build_object(
  'clinics',coalesce((select jsonb_agg(jsonb_build_object('id',c.id,'clinic_code',c.clinic_code,'name',c.name,'operating_mode',c.operating_mode,'status',c.status) order by c.name) from psychology.clinics c where c.organization_id=p_organization_id),'[]'::jsonb),
  'specialties',coalesce((select jsonb_agg(jsonb_build_object('id',s.id,'code',s.specialty_code,'name',s.name) order by s.name) from psychology.specialties s where s.status='active'),'[]'::jsonb),
  'professionals',coalesce((select jsonb_agg(jsonb_build_object('id',p.id,'code',p.professional_code,'full_name',p.full_name,'professional_type',p.professional_type,'specialty_id',p.specialty_id,'specialty',sp.name,'registration_number',p.registration_number,'registration_body',p.registration_body,'registration_expires_on',p.registration_expires_on,'status',p.status) order by p.full_name) from psychology.professionals p left join psychology.specialties sp on sp.id=p.specialty_id where p.organization_id=p_organization_id),'[]'::jsonb),
  'clinic_assignments',coalesce((select jsonb_agg(jsonb_build_object('professional_id',pc.professional_id,'clinic_id',pc.clinic_id,'status',pc.status)) from psychology.professional_clinics pc where pc.organization_id=p_organization_id),'[]'::jsonb),
  'service_assignments',coalesce((select jsonb_agg(jsonb_build_object('professional_id',ps.professional_id,'clinic_id',ps.clinic_id,'service_id',ps.service_id,'status',ps.status)) from psychology.professional_services ps where ps.organization_id=p_organization_id),'[]'::jsonb)
 ) into result;
 return result;
end;
$$;
revoke all on function public.psychology_team_directory(uuid,uuid) from public,anon,authenticated;
grant execute on function public.psychology_team_directory(uuid,uuid) to service_role;
