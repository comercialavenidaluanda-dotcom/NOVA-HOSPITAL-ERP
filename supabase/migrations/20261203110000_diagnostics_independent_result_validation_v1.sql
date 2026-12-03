-- Laboratory result validation: independent technical review.
-- Safe to reapply; preserves existing diagnostic records and audit triggers.

begin;

alter policy diagnostic_orders_update_scoped on clinical.diagnostic_orders
using (
  (core.has_org_permission(organization_id,'diagnostics.orders.manage')
   or core.has_org_permission(organization_id,'diagnostics.results.validate'))
  and (
    core.has_org_permission(organization_id,'clinical.scope.override')
    or core.has_facility_department_access(organization_id,facility_id,processing_department_id)
  )
)
with check (
  (core.has_org_permission(organization_id,'diagnostics.orders.manage')
   or core.has_org_permission(organization_id,'diagnostics.results.validate'))
  and (
    core.has_org_permission(organization_id,'clinical.scope.override')
    or core.has_facility_department_access(organization_id,facility_id,processing_department_id)
  )
);

create or replace function clinical.guard_diagnostic_order_update()
returns trigger
language plpgsql
set search_path to 'pg_catalog','clinical','core'
as $function$
begin
 if old.status in ('completed','cancelled') then
  raise exception 'Pedidos concluídos ou cancelados são imutáveis. Abra um novo pedido para corrigir o registo.';
 end if;
 if new.organization_id<>old.organization_id or new.facility_id<>old.facility_id or new.department_id<>old.department_id
 or new.processing_department_id<>old.processing_department_id or new.patient_id<>old.patient_id
 or new.encounter_id<>old.encounter_id or new.order_type<>old.order_type or new.test_name<>old.test_name
 or new.priority<>old.priority or new.clinical_indication is distinct from old.clinical_indication
 or new.catalog_item_id is distinct from old.catalog_item_id
 or new.requested_by<>old.requested_by or new.requested_at<>old.requested_at
 then raise exception 'Os dados originais do pedido são imutáveis.'; end if;

 if new.validated_by is distinct from old.validated_by then
  if new.validated_by is distinct from auth.uid() or not core.has_org_permission(new.organization_id,'diagnostics.results.validate')
  then raise exception 'A validação só pode ser registada pelo profissional autenticado e autorizado.'; end if;
 end if;

 if new.status is distinct from old.status then
  if not ((old.status='requested' and new.status in ('accepted','cancelled'))
   or (old.status='accepted' and new.status in ('collected','in_progress','cancelled'))
   or (old.status='collected' and new.status in ('in_progress','cancelled'))
   or (old.status='in_progress' and new.status in ('completed','cancelled')))
  then raise exception 'Transição de estado não permitida: % → %.',old.status,new.status; end if;
  if new.status='accepted' then new.accepted_at=coalesce(new.accepted_at,now()); end if;
  if new.status='collected' then new.collected_at=coalesce(new.collected_at,now()); end if;
  if new.status='in_progress' then new.started_at=coalesce(new.started_at,now()); end if;
  if new.status='completed' then
   if length(btrim(coalesce(new.result_summary,'')))<3 then raise exception 'Registe o resumo do resultado antes de concluir.'; end if;
   if new.validated_by is distinct from auth.uid() or not core.has_org_permission(new.organization_id,'diagnostics.results.validate')
   then raise exception 'A conclusão exige validação por profissional autorizado.'; end if;
   if new.processed_by is null or new.processed_by=auth.uid()
   then raise exception 'A validação final deve ser realizada por um profissional diferente daquele que registou os resultados.'; end if;
   if new.result_summary is distinct from old.result_summary
      or new.result_details is distinct from old.result_details
      or new.result_values is distinct from old.result_values
   then raise exception 'O validador não pode alterar os resultados; devolva o pedido ao profissional responsável para correcção.'; end if;
   new.validated_at=coalesce(new.validated_at,now());new.completed_at=coalesce(new.completed_at,now());
  end if;
  if new.status='cancelled' then new.cancelled_at=coalesce(new.cancelled_at,now()); end if;
 end if;

 if new.result_values is distinct from old.result_values and not core.has_org_permission(new.organization_id,'diagnostics.orders.manage') then
  raise exception 'Sem permissão para alterar resultados.'; end if;

 new.updated_at=now();new.updated_by=auth.uid();
 if new.status in ('accepted','collected','in_progress','completed','cancelled') then new.processed_by=coalesce(new.processed_by,auth.uid());end if;
 return new;
end;
$function$;

commit;
