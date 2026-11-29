create table if not exists hospital.inpatient_discharge_clearances (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id),
  facility_id uuid not null references core.facilities(id),
  department_id uuid not null references core.departments(id),
  admission_id uuid not null,
  clinical_cleared_by uuid references auth.users(id),
  clinical_cleared_at timestamptz,
  clinical_notes text,
  nursing_cleared_by uuid references auth.users(id),
  nursing_cleared_at timestamptz,
  nursing_notes text,
  medication_reconciled_by uuid references auth.users(id),
  medication_reconciled_at timestamptz,
  medication_notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint inpatient_discharge_clearance_admission_fk
    foreign key (admission_id, organization_id)
    references hospital.inpatient_admissions(id, organization_id),
  constraint inpatient_discharge_clearance_facility_department_scope
    foreign key (facility_id, organization_id)
    references core.facilities(id, organization_id),
  constraint inpatient_discharge_clearance_department_scope
    foreign key (department_id, organization_id)
    references core.departments(id, organization_id),
  constraint inpatient_discharge_clearance_one_per_admission unique (admission_id),
  constraint inpatient_discharge_clinical_pair check ((clinical_cleared_by is null) = (clinical_cleared_at is null)),
  constraint inpatient_discharge_nursing_pair check ((nursing_cleared_by is null) = (nursing_cleared_at is null)),
  constraint inpatient_discharge_medication_pair check ((medication_reconciled_by is null) = (medication_reconciled_at is null))
);
alter table hospital.inpatient_discharge_clearances enable row level security;
alter table hospital.inpatient_discharge_clearances force row level security;
drop policy if exists inpatient_discharge_clearances_read on hospital.inpatient_discharge_clearances;
create policy inpatient_discharge_clearances_read on hospital.inpatient_discharge_clearances
for select to authenticated
using (
  core.has_org_permission(organization_id,'hospital.inpatient.read')
  and core.has_facility_department_access(organization_id,facility_id,department_id)
);
revoke all on hospital.inpatient_discharge_clearances from anon, authenticated;
grant select on hospital.inpatient_discharge_clearances to authenticated;

create or replace function hospital.record_inpatient_discharge_clearance(
  p_organization_id uuid,
  p_admission_id uuid,
  p_clearance_type text,
  p_notes text
) returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user_id uuid := auth.uid();
  v_admission hospital.inpatient_admissions%rowtype;
  v_clearance hospital.inpatient_discharge_clearances%rowtype;
begin
  if v_user_id is null then raise exception 'Authentication required'; end if;
  if p_clearance_type not in ('clinical','nursing','medication') then
    raise exception 'Invalid discharge clearance type';
  end if;
  if p_notes is null or length(btrim(p_notes)) < 5 or length(p_notes) > 2000 then
    raise exception 'Clearance notes must contain between 5 and 2000 characters';
  end if;
  select * into v_admission from hospital.inpatient_admissions
  where id=p_admission_id and organization_id=p_organization_id for update;
  if not found or v_admission.status <> 'admitted' then
    raise exception 'Active inpatient admission not found';
  end if;
  if not core.has_facility_department_access(p_organization_id,v_admission.facility_id,v_admission.department_id) then
    raise exception 'Insufficient facility or department scope';
  end if;
  if p_clearance_type='clinical' and not core.has_org_permission(p_organization_id,'clinical.write') then
    raise exception 'Clinical clearance permission required';
  elsif p_clearance_type='nursing' and not core.has_org_permission(p_organization_id,'hospital.nursing.write') then
    raise exception 'Nursing clearance permission required';
  elsif p_clearance_type='medication'
    and not (core.has_org_permission(p_organization_id,'pharmacy.dispense')
      or core.has_org_permission(p_organization_id,'hospital.nursing.write')) then
    raise exception 'Medication reconciliation permission required';
  end if;
  insert into hospital.inpatient_discharge_clearances
    (organization_id,facility_id,department_id,admission_id)
  values (p_organization_id,v_admission.facility_id,v_admission.department_id,p_admission_id)
  on conflict (admission_id) do nothing;
  select * into v_clearance from hospital.inpatient_discharge_clearances
  where admission_id=p_admission_id and organization_id=p_organization_id for update;
  if p_clearance_type='clinical' then
    if v_clearance.clinical_cleared_by is not null then raise exception 'Clinical clearance already recorded'; end if;
    if v_clearance.nursing_cleared_by=v_user_id or v_clearance.medication_reconciled_by=v_user_id then
      raise exception 'Clearances must be completed by separate professionals';
    end if;
    update hospital.inpatient_discharge_clearances set clinical_cleared_by=v_user_id,
      clinical_cleared_at=now(),clinical_notes=btrim(p_notes),updated_at=now() where id=v_clearance.id;
  elsif p_clearance_type='nursing' then
    if v_clearance.nursing_cleared_by is not null then raise exception 'Nursing clearance already recorded'; end if;
    if v_clearance.clinical_cleared_by=v_user_id or v_clearance.medication_reconciled_by=v_user_id then
      raise exception 'Clearances must be completed by separate professionals';
    end if;
    update hospital.inpatient_discharge_clearances set nursing_cleared_by=v_user_id,
      nursing_cleared_at=now(),nursing_notes=btrim(p_notes),updated_at=now() where id=v_clearance.id;
  else
    if v_clearance.medication_reconciled_by is not null then raise exception 'Medication reconciliation already recorded'; end if;
    if v_clearance.clinical_cleared_by=v_user_id or v_clearance.nursing_cleared_by=v_user_id then
      raise exception 'Clearances must be completed by separate professionals';
    end if;
    update hospital.inpatient_discharge_clearances set medication_reconciled_by=v_user_id,
      medication_reconciled_at=now(),medication_notes=btrim(p_notes),updated_at=now() where id=v_clearance.id;
  end if;
  return v_clearance.id;
end;
$function$;
revoke all on function hospital.record_inpatient_discharge_clearance(uuid,uuid,text,text) from public, anon;
grant execute on function hospital.record_inpatient_discharge_clearance(uuid,uuid,text,text) to authenticated;

create or replace function hospital.get_inpatient_discharge_readiness(
  p_organization_id uuid,
  p_admission_id uuid
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_admission hospital.inpatient_admissions%rowtype;
  v_clearance hospital.inpatient_discharge_clearances%rowtype;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select * into v_admission from hospital.inpatient_admissions
  where id=p_admission_id and organization_id=p_organization_id;
  if not found then raise exception 'Inpatient admission not found'; end if;
  if not core.has_org_permission(p_organization_id,'hospital.inpatient.read')
    or not core.has_facility_department_access(p_organization_id,v_admission.facility_id,v_admission.department_id) then
    raise exception 'Insufficient permission to view discharge readiness';
  end if;
  select * into v_clearance from hospital.inpatient_discharge_clearances
  where admission_id=p_admission_id and organization_id=p_organization_id;
  return jsonb_build_object(
    'admission_id',p_admission_id,'admission_status',v_admission.status,
    'clinical_cleared',v_clearance.clinical_cleared_at is not null,
    'nursing_cleared',v_clearance.nursing_cleared_at is not null,
    'medication_reconciled',v_clearance.medication_reconciled_at is not null,
    'ready_for_discharge',v_admission.status='admitted'
      and v_clearance.clinical_cleared_at is not null
      and v_clearance.nursing_cleared_at is not null
      and v_clearance.medication_reconciled_at is not null,
    'clinical_cleared_at',v_clearance.clinical_cleared_at,
    'nursing_cleared_at',v_clearance.nursing_cleared_at,
    'medication_reconciled_at',v_clearance.medication_reconciled_at
  );
end;
$function$;
revoke all on function hospital.get_inpatient_discharge_readiness(uuid,uuid) from public, anon;
grant execute on function hospital.get_inpatient_discharge_readiness(uuid,uuid) to authenticated;
