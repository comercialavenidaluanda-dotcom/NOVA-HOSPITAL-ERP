-- OT-014 — server-side guard for maintenance work-order transitions
-- Additive: protects existing work orders without changing table structure or data.
create or replace function hospital.enforce_work_order_transition_guard()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_uid uuid := (select auth.uid());
begin
  if new.id is distinct from old.id
     or new.organization_id is distinct from old.organization_id
     or new.facility_id is distinct from old.facility_id
     or new.department_id is distinct from old.department_id
     or new.request_id is distinct from old.request_id
     or new.order_code is distinct from old.order_code
     or new.created_by is distinct from old.created_by then
    raise exception 'Os dados de identificação da ordem de trabalho são imutáveis.'
      using errcode = '42501';
  end if;

  if new.assigned_to is distinct from old.assigned_to then
    if not core.has_org_permission(old.organization_id, 'maintenance.work_order.assign')
       or not core.has_facility_department_access(old.organization_id, old.facility_id, old.department_id)
       or new.status not in ('approved','assigned')
       or new.assigned_to is distinct from v_uid then
      raise exception 'Sem autorização para alterar a atribuição desta ordem.'
        using errcode = '42501';
    end if;
  end if;

  if new.status is distinct from old.status then
    if old.status = 'approved' and new.status = 'assigned' then
      if not core.has_org_permission(old.organization_id, 'maintenance.work_order.assign')
         or not core.has_facility_department_access(old.organization_id, old.facility_id, old.department_id)
         or new.assigned_to is distinct from v_uid then
        raise exception 'É necessária permissão de atribuição e um técnico designado.'
          using errcode = '42501';
      end if;
    elsif old.status = 'assigned' and new.status = 'in_progress' then
      if new.assigned_to is distinct from v_uid
         or not core.has_org_permission(old.organization_id, 'maintenance.work_order.execute')
         or not core.has_facility_department_access(old.organization_id, old.facility_id, old.department_id) then
        raise exception 'Só o técnico atribuído pode iniciar esta ordem.'
          using errcode = '42501';
      end if;
    elsif old.status = 'waiting_parts' and new.status = 'in_progress' then
      if old.assigned_to is distinct from v_uid
         or not core.has_org_permission(old.organization_id, 'maintenance.work_order.execute')
         or not core.has_facility_department_access(old.organization_id, old.facility_id, old.department_id) then
        raise exception 'Só o técnico atribuído pode retomar esta ordem.'
          using errcode = '42501';
      end if;
    elsif old.status in ('in_progress','waiting_parts') and new.status = 'waiting_parts' then
      if old.assigned_to is distinct from v_uid
         or not core.has_org_permission(old.organization_id, 'maintenance.work_order.execute')
         or not core.has_facility_department_access(old.organization_id, old.facility_id, old.department_id) then
        raise exception 'Só o técnico atribuído pode colocar a ordem em espera.'
          using errcode = '42501';
      end if;
    elsif old.status in ('in_progress','waiting_parts') and new.status = 'completed' then
      if old.assigned_to is distinct from v_uid
         or not core.has_org_permission(old.organization_id, 'maintenance.work_order.execute')
         or not core.has_facility_department_access(old.organization_id, old.facility_id, old.department_id)
         or nullif(btrim(new.resolution_summary), '') is null
         or new.completed_at is null then
        raise exception 'A conclusão exige o técnico atribuído, permissão de execução e resumo técnico.'
          using errcode = '42501';
      end if;
    elsif old.status = 'completed' and new.status = 'validated' then
      if not core.has_org_permission(old.organization_id, 'maintenance.work_order.validate')
         or not core.has_facility_department_access(old.organization_id, old.facility_id, old.department_id)
         or v_uid is null
         or v_uid is not distinct from old.assigned_to
         or v_uid is not distinct from old.created_by
         or new.validated_by is distinct from v_uid
         or new.validated_at is null
         or old.completed_at is null then
        raise exception 'A validação exige um responsável autorizado diferente do autor e do técnico executor.'
          using errcode = '42501';
      end if;
    elsif new.status = 'cancelled' and old.status in ('approved','assigned') then
      if not core.has_org_permission(old.organization_id, 'maintenance.work_order.assign')
         or not core.has_facility_department_access(old.organization_id, old.facility_id, old.department_id) then
        raise exception 'Sem autorização para cancelar esta ordem.'
          using errcode = '42501';
      end if;
    else
      raise exception 'Transição de estado não permitida: % -> %.', old.status, new.status
        using errcode = '23514';
    end if;
  end if;

  if old.status in ('completed','validated')
     and new.resolution_summary is distinct from old.resolution_summary then
    raise exception 'O resumo técnico fica bloqueado após a conclusão da ordem.'
      using errcode = '42501';
  end if;

  if new.validated_by is distinct from old.validated_by
     or new.validated_at is distinct from old.validated_at then
    if not (old.status = 'completed' and new.status = 'validated') then
      raise exception 'Os campos de validação só podem ser definidos durante a validação.'
        using errcode = '42501';
    end if;
  end if;

  if new.completed_at is distinct from old.completed_at
     and not (old.status in ('in_progress','waiting_parts') and new.status = 'completed') then
    raise exception 'A data de conclusão só pode ser definida na transição para concluída.'
      using errcode = '42501';
  end if;

  return new;
end;
$function$;

revoke all on function hospital.enforce_work_order_transition_guard() from public, anon, authenticated;

drop trigger if exists maintenance_work_order_transition_guard
  on hospital.maintenance_work_orders;
create trigger maintenance_work_order_transition_guard
before update on hospital.maintenance_work_orders
for each row execute function hospital.enforce_work_order_transition_guard();

comment on function hospital.enforce_work_order_transition_guard() is
  'Enforces authorised maintenance work-order transitions and independent validation; OT-014.';
