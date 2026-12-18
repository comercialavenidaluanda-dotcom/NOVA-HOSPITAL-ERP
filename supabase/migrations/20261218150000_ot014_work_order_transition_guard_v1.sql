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


-- OT-015 — enforce Helpdesk ticket transitions at the database boundary.
-- The UI is not the authorization boundary: RLS controls who may update;
-- this trigger controls which state transitions and audit timestamps are valid.
create or replace function hospital.enforce_it_support_ticket_transition_guard()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $function$
declare
 v_uid uuid := (select auth.uid());
begin
 if v_uid is null
    or new.id is distinct from old.id
    or new.organization_id is distinct from old.organization_id
    or new.facility_id is distinct from old.facility_id
    or new.department_id is distinct from old.department_id
    or new.ticket_code is distinct from old.ticket_code
    or new.requester_user_id is distinct from old.requester_user_id
    or new.category is distinct from old.category
    or new.subject is distinct from old.subject
    or new.description is distinct from old.description
    or new.created_at is distinct from old.created_at then
  raise exception 'A identificação e o pedido original do ticket são imutáveis.' using errcode='42501';
 end if;

 if not core.has_org_permission(old.organization_id,'it.support.ticket.manage')
    or not core.has_facility_department_access(old.organization_id,old.facility_id,old.department_id) then
  raise exception 'Sem autorização para gerir este ticket.' using errcode='42501';
 end if;

 if new.assigned_to is distinct from old.assigned_to then
  if new.status<>'assigned' or new.assigned_to is distinct from v_uid then
   raise exception 'A atribuição deve ser assumida pelo próprio agente autenticado.' using errcode='42501';
  end if;
 end if;

 if new.status is distinct from old.status then
  if old.status in ('new','triage','reopened','assigned') and new.status='assigned' then
   if new.assigned_to is distinct from v_uid then
    raise exception 'O agente deve assumir o ticket para o atribuir.' using errcode='42501';
   end if;
   new.assigned_at:=coalesce(new.assigned_at,now());
  elsif old.status='assigned' and new.status='in_progress' then
   if old.assigned_to is distinct from v_uid then
    raise exception 'Só o agente atribuído pode iniciar o tratamento.' using errcode='42501';
   end if;
  elsif old.status in ('assigned','in_progress','waiting_user','waiting_vendor') and new.status='resolved' then
   new.resolved_at:=coalesce(new.resolved_at,now());
  elsif old.status='resolved' and new.status='closed' then
   new.closed_at:=coalesce(new.closed_at,now());
  elsif old.status in ('resolved','closed') and new.status='reopened' then
   new.resolved_at:=null;
   new.closed_at:=null;
  elsif old.status='new' and new.status='triage' then
   null;
  elsif old.status='in_progress' and new.status in ('waiting_user','waiting_vendor') then
   null;
  elsif old.status in ('waiting_user','waiting_vendor') and new.status='in_progress' then
   if old.assigned_to is distinct from v_uid then
    raise exception 'Só o agente atribuído pode retomar o ticket.' using errcode='42501';
   end if;
  else
   raise exception 'Transição de ticket não permitida: % -> %.',old.status,new.status using errcode='23514';
  end if;
 end if;

 if new.assigned_at is distinct from old.assigned_at
    and not (new.status='assigned' and (old.status<>'assigned' or new.assigned_to is distinct from old.assigned_to)) then
  raise exception 'A data de atribuição só pode mudar quando o ticket é atribuído.' using errcode='42501';
 end if;
 if new.resolved_at is distinct from old.resolved_at and new.status not in ('resolved','reopened') then
  raise exception 'A data de resolução só pode mudar ao resolver ou reabrir o ticket.' using errcode='42501';
 end if;
 if new.closed_at is distinct from old.closed_at and new.status not in ('closed','reopened') then
  raise exception 'A data de fecho só pode mudar ao fechar ou reabrir o ticket.' using errcode='42501';
 end if;
 if old.first_response_at is not null and new.first_response_at is distinct from old.first_response_at then
  raise exception 'A primeira resposta registada é imutável.' using errcode='42501';
 end if;
 if old.first_response_at is null and new.first_response_at is not null
    and new.status not in ('assigned','in_progress') then
  raise exception 'A primeira resposta só pode ser registada após a atribuição.' using errcode='42501';
 end if;
 if old.first_response_at is null and new.first_response_at is null
    and new.status in ('assigned','in_progress') then
  new.first_response_at:=now();
 end if;

 return new;
end;
$function$;

revoke all on function hospital.enforce_it_support_ticket_transition_guard() from public,anon,authenticated;
drop trigger if exists it_support_ticket_transition_guard on hospital.it_support_tickets;
create trigger it_support_ticket_transition_guard
before update on hospital.it_support_tickets
for each row execute function hospital.enforce_it_support_ticket_transition_guard();

comment on function hospital.enforce_it_support_ticket_transition_guard() is
 'Enforces authorised Helpdesk state transitions, self-assignment and immutable request history; OT-015.';
