-- OT-005: make physician-led discharge and non-fiscal discharge report atomic.
-- Existing administrator permissions are preserved; physicians gain the discharge action.
insert into core.role_permissions(role_id, permission_id)
select r.id, p.id
from core.roles r
join core.permissions p on p.permission_code = 'hospital.inpatient.discharge'
where r.role_key = 'physician'
  and r.status = 'active'
on conflict (role_id, permission_id) do nothing;

create or replace function hospital.discharge_inpatient_with_report(
  p_organization_id uuid,
  p_admission_id uuid,
  p_discharge_destination text,
  p_discharge_summary text,
  p_diagnosis text,
  p_treatment text,
  p_recommendations text
)
returns jsonb
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_admission hospital.inpatient_admissions%rowtype;
  v_movement_id uuid;
  v_document jsonb;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if p_diagnosis is null or length(btrim(p_diagnosis)) < 3 or length(p_diagnosis) > 2000 then
    raise exception 'Discharge diagnosis must contain between 3 and 2000 characters' using errcode = '22023';
  end if;
  if p_treatment is not null and length(p_treatment) > 3000 then
    raise exception 'Treatment summary cannot exceed 3000 characters' using errcode = '22023';
  end if;
  if p_recommendations is not null and length(p_recommendations) > 3000 then
    raise exception 'Discharge recommendations cannot exceed 3000 characters' using errcode = '22023';
  end if;

  select *
    into v_admission
  from hospital.inpatient_admissions
  where id = p_admission_id
    and organization_id = p_organization_id
  for update;

  if not found or v_admission.status <> 'admitted' then
    raise exception 'Active inpatient admission not found' using errcode = 'P0002';
  end if;

  v_movement_id := hospital.discharge_inpatient(
    p_organization_id,
    p_admission_id,
    p_discharge_destination,
    p_discharge_summary
  );

  -- api_issue_document enforces the clinical document permission and active professional profile.
  -- Any failure rolls back the discharge and bed release in this same transaction.
  v_document := public.api_issue_document(
    p_organization_id,
    'RELATORIO_ALTA',
    v_admission.patient_id,
    'inpatient_admission',
    p_admission_id,
    jsonb_build_object(
      'admission_number', v_admission.admission_number,
      'admission_summary', btrim(p_discharge_summary),
      'diagnosis', btrim(p_diagnosis),
      'treatment', nullif(btrim(coalesce(p_treatment, '')), ''),
      'recommendations', nullif(btrim(coalesce(p_recommendations, '')), ''),
      'discharge_destination', nullif(btrim(coalesce(p_discharge_destination, '')), ''),
      'discharged_at', now()
    )
  );

  return jsonb_build_object(
    'movement_id', v_movement_id,
    'document', v_document,
    'discharge_status', 'discharged'
  );
end;
$function$;

revoke all on function hospital.discharge_inpatient_with_report(uuid,uuid,text,text,text,text,text) from public;
revoke all on function hospital.discharge_inpatient_with_report(uuid,uuid,text,text,text,text,text) from anon;
grant execute on function hospital.discharge_inpatient_with_report(uuid,uuid,text,text,text,text,text) to authenticated;
comment on function hospital.discharge_inpatient_with_report(uuid,uuid,text,text,text,text,text)
is 'Conclui alta hospitalar e emite o relatório clínico não fiscal numa única transacção; exige validações, permissões e profissional activo.';
