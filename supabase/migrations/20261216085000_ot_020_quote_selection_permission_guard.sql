-- OT-020: quote selection requires both quote management and order management.
create or replace function public.api_create_order_from_quote(p_organization_id uuid,p_quote_id uuid,p_expected_delivery_date date,p_payment_terms text,p_delivery_terms text,p_notes text)
returns jsonb language plpgsql security invoker set search_path=pg_catalog,public,hospital,core as $$
declare q hospital.procurement_quotes%rowtype; r hospital.procurement_requisitions%rowtype; o hospital.procurement_orders%rowtype; i record;
begin
 if auth.uid() is null or not core.has_org_permission(p_organization_id,'procurement.order.manage') or not core.has_org_permission(p_organization_id,'procurement.quote.manage') then raise exception 'Sem permissão para seleccionar cotações e criar encomendas.' using errcode='42501'; end if;
 select * into q from hospital.procurement_quotes where id=p_quote_id and organization_id=p_organization_id for update;
 if not found or q.status not in ('received','under_review') then raise exception 'Cotação indisponível.' using errcode='55000'; end if;
 select * into r from hospital.procurement_requisitions where id=q.requisition_id and organization_id=p_organization_id for update;
 if r.status<>'approved' then raise exception 'Requisição não aprovada.' using errcode='55000'; end if;
 if exists(select 1 from hospital.procurement_orders where quote_id=q.id and organization_id=p_organization_id and status<>'cancelled') then raise exception 'Cotação já convertida.' using errcode='23505'; end if;
 insert into hospital.procurement_orders(organization_id,facility_id,requisition_id,quote_id,supplier_id,expected_delivery_date,currency_code,subtotal,tax_total,total_amount,status,payment_terms,delivery_terms,notes,created_by)
 values(p_organization_id,q.facility_id,r.id,q.id,q.supplier_id,p_expected_delivery_date,q.currency_code,q.subtotal,q.tax_total,q.total_amount,'draft',coalesce(p_payment_terms,q.payment_terms),p_delivery_terms,p_notes,auth.uid()) returning * into o;
 for i in select qi.*,ri.item_description,ri.unit_of_measure from hospital.procurement_quote_items qi join hospital.procurement_requisition_items ri on ri.id=qi.requisition_item_id where qi.quote_id=q.id and qi.organization_id=p_organization_id loop
  insert into hospital.procurement_order_items(organization_id,facility_id,order_id,requisition_item_id,item_description,quantity_ordered,unit_of_measure,unit_price,tax_rate,line_total)
  values(p_organization_id,q.facility_id,o.id,i.requisition_item_id,i.item_description,i.quantity,i.unit_of_measure,i.unit_price,i.tax_rate,i.line_total);
 end loop;
 update hospital.procurement_quotes set status='selected',updated_at=now() where id=q.id;
 insert into hospital.procurement_events(organization_id,facility_id,entity_type,entity_id,event_type,new_status,event_note) values(p_organization_id,o.facility_id,'order',o.id,'created','draft','Encomenda criada a partir da cotação.');
 return jsonb_build_object('id',o.id,'order_number',o.order_number,'status',o.status,'total_amount',o.total_amount);
end $$;