-- OT-020D — idempotent procurement receipt and facility-scoped receipt access.
-- Existing receipt rows were audited: 0 rows, so the unique reference index is safe.
create unique index if not exists procurement_receipts_order_delivery_ref_uidx
on hospital.procurement_receipts(
 organization_id,order_id,lower(btrim(delivery_note_reference))
)
where nullif(btrim(delivery_note_reference),'') is not null;

create or replace function public.api_receive_procurement_order(
 p_organization_id uuid,
 p_order_id uuid,
 p_delivery_note_reference text,
 p_notes text,
 p_items jsonb
) returns jsonb
language plpgsql
set search_path='pg_catalog','public','hospital','core'
as $function$
declare
 vo hospital.procurement_orders%rowtype;
 vrec hospital.procurement_receipts%rowtype;
 vi jsonb;
 voi hospital.procurement_order_items%rowtype;
 v_qty numeric;
 v_count integer:=0;
 v_remaining boolean;
 v_expected_count integer;
begin
 if auth.uid() is null then
  raise exception 'Sessão autenticada obrigatória.' using errcode='42501';
 end if;
 if not core.has_org_permission(p_organization_id,'procurement.receipt.manage') then
  raise exception 'Sem permissão para registar recepções.' using errcode='42501';
 end if;
 if nullif(btrim(coalesce(p_delivery_note_reference,'')),'') is null
    or length(btrim(p_delivery_note_reference))>120 then
  raise exception 'A referência da guia de remessa ou referência interna é obrigatória (máximo 120 caracteres).' using errcode='22023';
 end if;
 if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then
  raise exception 'Indique pelo menos uma linha recebida.' using errcode='22023';
 end if;
 if exists(
  select 1 from jsonb_array_elements(p_items) as x(value)
  group by x.value->>'order_item_id' having count(*)>1
 ) then
  raise exception 'Cada linha da encomenda só pode constar uma vez na recepção.' using errcode='22023';
 end if;

 select * into vo from hospital.procurement_orders
 where id=p_order_id and organization_id=p_organization_id
 for update;
 if not found then
  raise exception 'Encomenda não encontrada nesta instituição.' using errcode='55000';
 end if;
 if not core.has_facility_department_access(
   p_organization_id,vo.facility_id,
   (select r.department_id from hospital.procurement_requisitions r
    where r.id=vo.requisition_id and r.organization_id=p_organization_id)
 ) then
  raise exception 'Sem acesso à unidade/departamento da encomenda.' using errcode='42501';
 end if;

 -- A retry with the same delivery-note reference is successful only when
 -- the entire payload matches the already confirmed receipt.
 select * into vrec from hospital.procurement_receipts r
 where r.organization_id=p_organization_id and r.order_id=p_order_id
   and lower(btrim(r.delivery_note_reference))=lower(btrim(p_delivery_note_reference))
 for update;
 if found then
  if vrec.status<>'confirmed' or vrec.notes is distinct from p_notes then
   raise exception 'A referência de recepção já existe com conteúdo diferente.' using errcode='22023';
  end if;
  select count(*) into v_expected_count from hospital.procurement_receipt_items
  where organization_id=p_organization_id and receipt_id=vrec.id;
  if v_expected_count<>jsonb_array_length(p_items) then
   raise exception 'A referência já foi usada com um conjunto de linhas diferente.' using errcode='22023';
  end if;
  if exists(
   select 1
   from jsonb_array_elements(p_items) as x(value)
   left join hospital.procurement_order_items oi
     on oi.id=(x.value->>'order_item_id')::uuid
    and oi.order_id=p_order_id and oi.organization_id=p_organization_id
   left join hospital.procurement_receipt_items ri
     on ri.receipt_id=vrec.id and ri.order_item_id=oi.id
    and ri.organization_id=p_organization_id
   where oi.id is null or ri.id is null
      or ri.quantity_received is distinct from nullif(x.value->>'quantity_received','')::numeric
      or ri.condition is distinct from coalesce(x.value->>'condition','good')
      or ri.notes is distinct from (x.value->>'notes')
  ) then
   raise exception 'A referência já foi usada com quantidades, condições ou notas diferentes.' using errcode='22023';
  end if;
  return jsonb_build_object(
   'id',vrec.id,'receipt_number',vrec.receipt_number,
   'order_status',vo.status,'status','already_processed'
  );
 end if;

 if vo.status not in ('issued','partially_received') then
  raise exception 'A encomenda não está disponível para recepção.' using errcode='55000';
 end if;

 insert into hospital.procurement_receipts(
  organization_id,facility_id,order_id,status,delivery_note_reference,notes,received_by
 ) values(
  p_organization_id,vo.facility_id,vo.id,'confirmed',btrim(p_delivery_note_reference),p_notes,auth.uid()
 ) returning * into vrec;

 for vi in select value from jsonb_array_elements(p_items) loop
  select * into voi from hospital.procurement_order_items
  where id=(vi->>'order_item_id')::uuid and order_id=vo.id
    and organization_id=p_organization_id for update;
  if not found then
   raise exception 'Linha de encomenda inválida.' using errcode='23503';
  end if;
  v_qty:=nullif(vi->>'quantity_received','')::numeric;
  if v_qty is null or v_qty<=0 or v_qty>(voi.quantity_ordered-voi.quantity_received) then
   raise exception 'Quantidade recebida excede a quantidade pendente.' using errcode='22023';
  end if;
  if coalesce(vi->>'condition','good') not in ('good','damaged','incomplete','rejected') then
   raise exception 'Estado do artigo inválido.' using errcode='22023';
  end if;
  update hospital.procurement_order_items
   set quantity_received=quantity_received+v_qty where id=voi.id;
  insert into hospital.procurement_receipt_items(
   organization_id,facility_id,receipt_id,order_item_id,quantity_received,condition,notes
  ) values(
   p_organization_id,vo.facility_id,vrec.id,voi.id,v_qty,
   coalesce(vi->>'condition','good'),vi->>'notes'
  );
  v_count:=v_count+1;
 end loop;

 select exists(
  select 1 from hospital.procurement_order_items
  where order_id=vo.id and organization_id=p_organization_id
    and quantity_received<quantity_ordered
 ) into v_remaining;
 update hospital.procurement_orders
 set status=case when v_remaining then 'partially_received' else 'received' end,
     updated_at=now()
 where id=vo.id and organization_id=p_organization_id;

 insert into hospital.procurement_events(
  organization_id,facility_id,entity_type,entity_id,event_type,
  previous_status,new_status,event_note,metadata
 ) values(
  p_organization_id,vo.facility_id,'receipt',vrec.id,'confirmed',
  'draft','confirmed',p_notes,jsonb_build_object('order_id',vo.id,'line_count',v_count)
 );
 insert into hospital.procurement_events(
  organization_id,facility_id,entity_type,entity_id,event_type,
  previous_status,new_status,event_note
 ) values(
  p_organization_id,vo.facility_id,'order',vo.id,'receipt_registered',
  vo.status,case when v_remaining then 'partially_received' else 'received' end,
  'Recepção de mercadorias registada.'
 );
 return jsonb_build_object(
  'id',vrec.id,'receipt_number',vrec.receipt_number,
  'order_status',case when v_remaining then 'partially_received' else 'received' end,
  'status','created'
 );
end;
$function$;

comment on function public.api_receive_procurement_order(uuid,uuid,text,text,jsonb) is
 'Receives procurement lines with facility scope and idempotency by normalized delivery-note reference; rejects payload reuse with different content. OT-020D.';

-- Scope receipt records to the facility/department of their parent order.
drop policy if exists procurement_receipts_manage on hospital.procurement_receipts;
create policy procurement_receipts_manage
on hospital.procurement_receipts
for all to authenticated
using (
 core.has_org_permission(organization_id,'procurement.receipt.manage')
 and core.has_facility_department_access(
  organization_id,facility_id,
  (select r.department_id from hospital.procurement_orders o
   left join hospital.procurement_requisitions r
     on r.id=o.requisition_id and r.organization_id=o.organization_id
   where o.id=procurement_receipts.order_id and o.organization_id=procurement_receipts.organization_id)
 )
)
with check (
 core.has_org_permission(organization_id,'procurement.receipt.manage')
 and core.has_facility_department_access(
  organization_id,facility_id,
  (select r.department_id from hospital.procurement_orders o
   left join hospital.procurement_requisitions r
     on r.id=o.requisition_id and r.organization_id=o.organization_id
   where o.id=procurement_receipts.order_id and o.organization_id=procurement_receipts.organization_id)
 )
);

drop policy if exists procurement_receipts_read on hospital.procurement_receipts;
create policy procurement_receipts_read
on hospital.procurement_receipts
for select to authenticated
using (
 (core.has_org_permission(organization_id,'procurement.read')
  or core.has_org_permission(organization_id,'procurement.receipt.manage'))
 and core.has_facility_department_access(
  organization_id,facility_id,
  (select r.department_id from hospital.procurement_orders o
   left join hospital.procurement_requisitions r
     on r.id=o.requisition_id and r.organization_id=o.organization_id
   where o.id=procurement_receipts.order_id and o.organization_id=procurement_receipts.organization_id)
 )
);

drop policy if exists procurement_receipt_items_manage on hospital.procurement_receipt_items;
create policy procurement_receipt_items_manage
on hospital.procurement_receipt_items
for all to authenticated
using (
 core.has_org_permission(organization_id,'procurement.receipt.manage')
 and core.has_facility_department_access(
  organization_id,facility_id,
  (select r.department_id from hospital.procurement_orders o
   left join hospital.procurement_requisitions r
     on r.id=o.requisition_id and r.organization_id=o.organization_id
   where o.id=procurement_receipt_items.receipt_id
     and o.organization_id=procurement_receipt_items.organization_id)
 )
)
with check (
 core.has_org_permission(organization_id,'procurement.receipt.manage')
 and core.has_facility_department_access(
  organization_id,facility_id,
  (select r.department_id from hospital.procurement_orders o
   left join hospital.procurement_requisitions r
     on r.id=o.requisition_id and r.organization_id=o.organization_id
   join hospital.procurement_receipts pr
     on pr.order_id=o.id and pr.organization_id=o.organization_id
   where pr.id=procurement_receipt_items.receipt_id
     and o.organization_id=procurement_receipt_items.organization_id)
 )
);

drop policy if exists procurement_receipt_items_read on hospital.procurement_receipt_items;
create policy procurement_receipt_items_read
on hospital.procurement_receipt_items
for select to authenticated
using (
 (core.has_org_permission(organization_id,'procurement.read')
  or core.has_org_permission(organization_id,'procurement.receipt.manage'))
 and core.has_facility_department_access(
  organization_id,facility_id,
  (select r.department_id from hospital.procurement_receipts pr
   join hospital.procurement_orders o on o.id=pr.order_id and o.organization_id=pr.organization_id
   left join hospital.procurement_requisitions r on r.id=o.requisition_id and r.organization_id=o.organization_id
   where pr.id=procurement_receipt_items.receipt_id
     and pr.organization_id=procurement_receipt_items.organization_id)
 )
);

drop policy if exists procurement_order_items_receipt_asset_update on hospital.procurement_order_items;
create policy procurement_order_items_receipt_asset_update
on hospital.procurement_order_items
for update to authenticated
using (
 (core.has_org_permission(organization_id,'procurement.receipt.manage')
  or core.has_org_permission(organization_id,'maintenance.asset.manage'))
 and exists(
  select 1 from hospital.procurement_orders o
  left join hospital.procurement_requisitions r
    on r.id=o.requisition_id and r.organization_id=o.organization_id
  where o.id=procurement_order_items.order_id and o.organization_id=procurement_order_items.organization_id
    and core.has_facility_department_access(o.organization_id,o.facility_id,r.department_id)
 )
)
with check (
 (core.has_org_permission(organization_id,'procurement.receipt.manage')
  or core.has_org_permission(organization_id,'maintenance.asset.manage'))
 and exists(
  select 1 from hospital.procurement_orders o
  left join hospital.procurement_requisitions r
    on r.id=o.requisition_id and r.organization_id=o.organization_id
  where o.id=procurement_order_items.order_id and o.organization_id=procurement_order_items.organization_id
    and core.has_facility_department_access(o.organization_id,o.facility_id,r.department_id)
 )
);

drop policy if exists procurement_orders_update on hospital.procurement_orders;
create policy procurement_orders_update
on hospital.procurement_orders
for update to authenticated
using (
 core.has_org_permission(organization_id,'procurement.order.manage')
 or core.has_org_permission(organization_id,'procurement.order.approve')
 or (
  core.has_org_permission(organization_id,'procurement.receipt.manage')
  and core.has_facility_department_access(
   organization_id,facility_id,
   (select r.department_id from hospital.procurement_requisitions r
    where r.id=procurement_orders.requisition_id and r.organization_id=procurement_orders.organization_id)
  )
 )
)
with check (
 core.has_org_permission(organization_id,'procurement.order.manage')
 or core.has_org_permission(organization_id,'procurement.order.approve')
 or (
  core.has_org_permission(organization_id,'procurement.receipt.manage')
  and core.has_facility_department_access(
   organization_id,facility_id,
   (select r.department_id from hospital.procurement_requisitions r
    where r.id=procurement_orders.requisition_id and r.organization_id=procurement_orders.organization_id)
  )
 )
);
