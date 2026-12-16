-- One asset row represents one individually identified capital good.
-- Multiple-unit deliveries must be split into separate order lines for serial-level inventory.
create or replace function public.api_register_received_procurement_asset(
 p_organization_id uuid,p_order_item_id uuid,p_asset_code text,p_asset_name text,p_category text,
 p_department_id uuid default null,p_location_label text default null,p_serial_number text default null,
 p_barcode text default null,p_warranty_end date default null,p_invoice_reference text default null
) returns jsonb language plpgsql security invoker
set search_path=pg_catalog,public,hospital,core,pharmacy as $$
declare oi hospital.procurement_order_items%rowtype; o hospital.procurement_orders%rowtype; a hospital.fixed_assets%rowtype; supplier_name text;
begin
 if auth.uid() is null or not core.has_org_permission(p_organization_id,'procurement.receipt.manage') or not core.has_org_permission(p_organization_id,'maintenance.asset.manage') then raise exception 'São necessárias permissões de recepção e gestão patrimonial.' using errcode='42501'; end if;
 select * into oi from hospital.procurement_order_items where id=p_order_item_id and organization_id=p_organization_id for update;
 if not found or oi.quantity_received<=0 then raise exception 'O artigo ainda não foi recebido.' using errcode='55000'; end if;
 if oi.quantity_ordered<>1 or oi.quantity_received<>1 then raise exception 'Para controlo individual de património, cada equipamento deve constar numa linha de encomenda com quantidade 1 e recepção total.' using errcode='22023'; end if;
 if oi.asset_id is not null then raise exception 'Este artigo já está associado ao património.' using errcode='23505'; end if;
 select * into o from hospital.procurement_orders where id=oi.order_id and organization_id=p_organization_id;
 if not found or o.status not in ('partially_received','received') then raise exception 'A encomenda ainda não tem recepção confirmada.' using errcode='55000'; end if;
 if nullif(trim(p_asset_code),'') is null or nullif(trim(p_asset_name),'') is null then raise exception 'Código e designação patrimonial são obrigatórios.' using errcode='22023'; end if;
 if p_category not in ('medical_equipment','it_equipment','furniture','building_infrastructure','vehicle','power_equipment','other') then raise exception 'Categoria patrimonial inválida.' using errcode='22023'; end if;
 select s.legal_name into supplier_name from hospital.procurement_orders po join pharmacy.suppliers s on s.id=po.supplier_id and s.organization_id=po.organization_id where po.id=o.id;
 insert into hospital.fixed_assets(organization_id,facility_id,department_id,asset_code,asset_name,category,serial_number,barcode,acquisition_date,acquisition_cost,currency_code,supplier_name,invoice_reference,asset_condition,operational_status,location_label,warranty_end,metadata,created_by)
 values(p_organization_id,o.facility_id,p_department_id,nullif(trim(p_asset_code),''),nullif(trim(p_asset_name),''),p_category,nullif(trim(p_serial_number),''),nullif(trim(p_barcode),''),current_date,oi.unit_price,o.currency_code,supplier_name,nullif(trim(p_invoice_reference),''),'good','active',nullif(trim(p_location_label),''),p_warranty_end,jsonb_build_object('source','procurement','order_id',o.id,'order_item_id',oi.id,'received_quantity',oi.quantity_received),auth.uid()) returning * into a;
 update hospital.procurement_order_items set asset_id=a.id where id=oi.id;
 insert into hospital.fixed_asset_events(organization_id,facility_id,asset_id,event_type,new_value,event_note,actor_user_id) values(p_organization_id,o.facility_id,a.id,'registered',jsonb_build_object('asset_code',a.asset_code,'asset_name',a.asset_name,'source_order',o.order_number),'Bem criado a partir da recepção de uma encomenda.',auth.uid());
 insert into hospital.procurement_events(organization_id,facility_id,entity_type,entity_id,event_type,new_status,event_note,metadata) values(p_organization_id,o.facility_id,'order',o.id,'asset_registered','linked','Bem patrimonial criado e associado.',jsonb_build_object('asset_id',a.id,'asset_code',a.asset_code,'order_item_id',oi.id));
 return jsonb_build_object('asset_id',a.id,'asset_code',a.asset_code,'asset_name',a.asset_name);
end $$;
revoke all on function public.api_register_received_procurement_asset(uuid,uuid,text,text,text,uuid,text,text,text,date,text) from public,anon;
grant execute on function public.api_register_received_procurement_asset(uuid,uuid,text,text,text,uuid,text,text,text,date,text) to authenticated;