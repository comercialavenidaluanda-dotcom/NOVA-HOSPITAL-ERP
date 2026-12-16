create or replace function public.api_create_order_from_quote(
 p_organization_id uuid,p_quote_id uuid,p_expected_delivery_date date default null,
 p_payment_terms text default null,p_delivery_terms text default null,p_notes text default null
) returns jsonb language plpgsql security invoker
set search_path=pg_catalog,public,hospital,core as $$
declare q hospital.procurement_quotes%rowtype; r hospital.procurement_requisitions%rowtype; o hospital.procurement_orders%rowtype; qi record; item_count integer:=0;
begin
 if auth.uid() is null then raise exception 'Sessão autenticada obrigatória.' using errcode='42501'; end if;
 if not core.has_org_permission(p_organization_id,'procurement.order.manage') or not core.has_org_permission(p_organization_id,'procurement.quote.manage') then raise exception 'São necessárias permissões de gestão de cotações e encomendas.' using errcode='42501'; end if;
 select * into q from hospital.procurement_quotes where id=p_quote_id and organization_id=p_organization_id for update;
 if not found or q.status not in ('received','under_review') then raise exception 'Cotação inexistente ou não disponível para selecção.' using errcode='55000'; end if;
 select * into r from hospital.procurement_requisitions where id=q.requisition_id and organization_id=p_organization_id for update;
 if not found or r.status<>'approved' then raise exception 'A requisição associada tem de estar aprovada.' using errcode='55000'; end if;
 if exists(select 1 from hospital.procurement_orders where organization_id=p_organization_id and quote_id=q.id and status<>'cancelled') then raise exception 'Esta cotação já originou uma encomenda.' using errcode='23505'; end if;
 if exists(select 1 from hospital.procurement_quotes other where other.organization_id=p_organization_id and other.requisition_id=q.requisition_id and other.status='selected') then raise exception 'Já existe uma cotação seleccionada para esta requisição.' using errcode='23505'; end if;
 select count(*) into item_count from hospital.procurement_quote_items where organization_id=p_organization_id and quote_id=q.id;
 if item_count=0 then raise exception 'A cotação não contém linhas.' using errcode='22023'; end if;
 insert into hospital.procurement_orders(organization_id,facility_id,requisition_id,quote_id,supplier_id,expected_delivery_date,currency_code,subtotal,tax_total,total_amount,status,payment_terms,delivery_terms,notes,created_by)
 values(p_organization_id,q.facility_id,r.id,q.id,q.supplier_id,p_expected_delivery_date,q.currency_code,q.subtotal,q.tax_total,q.total_amount,'draft',coalesce(p_payment_terms,q.payment_terms),p_delivery_terms,p_notes,auth.uid()) returning * into o;
 for qi in select qitem.*,ri.item_description,ri.unit_of_measure from hospital.procurement_quote_items qitem join hospital.procurement_requisition_items ri on ri.id=qitem.requisition_item_id and ri.organization_id=qitem.organization_id where qitem.organization_id=p_organization_id and qitem.quote_id=q.id loop
  insert into hospital.procurement_order_items(organization_id,facility_id,order_id,requisition_item_id,item_description,quantity_ordered,unit_of_measure,unit_price,tax_rate,line_total)
  values(p_organization_id,q.facility_id,o.id,qi.requisition_item_id,qi.item_description,qi.quantity,qi.unit_of_measure,qi.unit_price,qi.tax_rate,qi.line_total);
 end loop;
 update hospital.procurement_quotes set status='selected',updated_at=now() where id=q.id and organization_id=p_organization_id;
 insert into hospital.procurement_events(organization_id,facility_id,entity_type,entity_id,event_type,new_status,event_note,metadata)
 values(p_organization_id,o.facility_id,'order',o.id,'created','draft','Encomenda criada a partir da cotação seleccionada.',jsonb_build_object('quote_id',q.id,'requisition_id',r.id,'supplier_id',q.supplier_id));
 return jsonb_build_object('id',o.id,'order_number',o.order_number,'status',o.status,'total_amount',o.total_amount,'currency_code',o.currency_code);
end $$;
revoke all on function public.api_create_order_from_quote(uuid,uuid,date,text,text,text) from public,anon;
grant execute on function public.api_create_order_from_quote(uuid,uuid,date,text,text,text) to authenticated;