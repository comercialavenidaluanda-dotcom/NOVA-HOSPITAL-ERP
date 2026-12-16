-- OT-020 procurement lifecycle RPCs (applied to Supabase project kpeoczaqxucumgunfweq)
-- SECURITY INVOKER preserves RLS; every operation checks organization permissions.
create or replace function public.api_review_procurement_requisition(p_organization_id uuid,p_requisition_id uuid,p_decision text,p_note text default null)
returns jsonb language plpgsql security invoker set search_path=pg_catalog,public,hospital,core as $$
declare v hospital.procurement_requisitions%rowtype; s text;
begin
 if auth.uid() is null or not core.has_org_permission(p_organization_id,'procurement.requisition.approve') then raise exception 'Sem permissão.' using errcode='42501'; end if;
 if p_decision not in ('approve','reject') then raise exception 'Decisão inválida.' using errcode='22023'; end if;
 select * into v from hospital.procurement_requisitions where id=p_requisition_id and organization_id=p_organization_id for update;
 if not found or v.status not in ('submitted','under_review') then raise exception 'Requisição indisponível.' using errcode='55000'; end if;
 s:=case when p_decision='approve' then 'approved' else 'rejected' end;
 update hospital.procurement_requisitions set status=s,reviewed_by=auth.uid(),reviewed_at=now(),approved_by=case when s='approved' then auth.uid() end,approved_at=case when s='approved' then now() end,rejected_by=case when s='rejected' then auth.uid() end,rejected_at=case when s='rejected' then now() end,rejection_reason=case when s='rejected' then nullif(trim(p_note),'') end,updated_at=now() where id=v.id;
 insert into hospital.procurement_events(organization_id,facility_id,entity_type,entity_id,event_type,previous_status,new_status,event_note) values(v.organization_id,v.facility_id,'requisition',v.id,s,v.status,s,p_note);
 return jsonb_build_object('id',v.id,'request_code',v.request_code,'status',s);
end $$;
revoke all on function public.api_review_procurement_requisition(uuid,uuid,text,text) from public,anon;
grant execute on function public.api_review_procurement_requisition(uuid,uuid,text,text) to authenticated;

create or replace function public.api_create_procurement_quote(p_organization_id uuid,p_requisition_id uuid,p_supplier_id uuid,p_quote_number text,p_currency_code text,p_valid_until date,p_delivery_days integer,p_payment_terms text,p_notes text,p_items jsonb)
returns jsonb language plpgsql security invoker set search_path=pg_catalog,public,hospital,pharmacy,core as $$
declare r hospital.procurement_requisitions%rowtype; q hospital.procurement_quotes%rowtype; x jsonb; ri hospital.procurement_requisition_items%rowtype; qty numeric; price numeric; tax numeric; line numeric; sub numeric:=0; taxes numeric:=0;
begin
 if auth.uid() is null or not core.has_org_permission(p_organization_id,'procurement.quote.manage') then raise exception 'Sem permissão.' using errcode='42501'; end if;
 select * into r from hospital.procurement_requisitions where id=p_requisition_id and organization_id=p_organization_id for update;
 if not found or r.status not in ('approved','under_review') then raise exception 'Requisição não aprovada.' using errcode='55000'; end if;
 if not exists(select 1 from pharmacy.suppliers where id=p_supplier_id and organization_id=p_organization_id) then raise exception 'Fornecedor inválido.' using errcode='23503'; end if;
 if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'Cotação sem linhas.' using errcode='22023'; end if;
 insert into hospital.procurement_quotes(organization_id,facility_id,requisition_id,supplier_id,quote_number,currency_code,valid_until,delivery_days,payment_terms,notes,created_by)
 values(p_organization_id,r.facility_id,r.id,p_supplier_id,nullif(trim(p_quote_number),''),upper(p_currency_code),p_valid_until,p_delivery_days,p_payment_terms,p_notes,auth.uid()) returning * into q;
 for x in select value from jsonb_array_elements(p_items) loop
  select * into ri from hospital.procurement_requisition_items where id=(x->>'requisition_item_id')::uuid and requisition_id=r.id and organization_id=p_organization_id;
  if not found then raise exception 'Linha da requisição inválida.' using errcode='23503'; end if;
  qty:=(x->>'quantity')::numeric; price:=(x->>'unit_price')::numeric; tax:=coalesce((x->>'tax_rate')::numeric,0);
  if qty<=0 or qty>ri.quantity or price<0 or tax<0 or tax>100 then raise exception 'Quantidade/preço/imposto inválido.' using errcode='22023'; end if;
  line:=round(qty*price,2); sub:=sub+line; taxes:=taxes+round(line*tax/100,2);
  insert into hospital.procurement_quote_items(organization_id,facility_id,quote_id,requisition_item_id,quantity,unit_price,tax_rate,line_total) values(p_organization_id,r.facility_id,q.id,ri.id,qty,price,tax,line);
 end loop;
 update hospital.procurement_quotes set subtotal=sub,tax_total=taxes,total_amount=sub+taxes,updated_at=now() where id=q.id;
 insert into hospital.procurement_events(organization_id,facility_id,entity_type,entity_id,event_type,new_status,event_note) values(p_organization_id,r.facility_id,'quote',q.id,'created','received','Cotação registada.');
 return jsonb_build_object('id',q.id,'total_amount',sub+taxes,'status','received');
end $$;
revoke all on function public.api_create_procurement_quote(uuid,uuid,uuid,text,text,date,integer,text,text,jsonb) from public,anon;
grant execute on function public.api_create_procurement_quote(uuid,uuid,uuid,text,text,date,integer,text,text,jsonb) to authenticated;

create or replace function public.api_create_order_from_quote(p_organization_id uuid,p_quote_id uuid,p_expected_delivery_date date,p_payment_terms text,p_delivery_terms text,p_notes text)
returns jsonb language plpgsql security invoker set search_path=pg_catalog,public,hospital,core as $$
declare q hospital.procurement_quotes%rowtype; r hospital.procurement_requisitions%rowtype; o hospital.procurement_orders%rowtype; i record;
begin
 if auth.uid() is null or not core.has_org_permission(p_organization_id,'procurement.order.manage') then raise exception 'Sem permissão.' using errcode='42501'; end if;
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
revoke all on function public.api_create_order_from_quote(uuid,uuid,date,text,text,text) from public,anon;
grant execute on function public.api_create_order_from_quote(uuid,uuid,date,text,text,text) to authenticated;

create or replace function public.api_approve_procurement_order(p_organization_id uuid,p_order_id uuid,p_decision text,p_note text default null)
returns jsonb language plpgsql security invoker set search_path=pg_catalog,public,hospital,core as $$
declare o hospital.procurement_orders%rowtype; s text;
begin
 if auth.uid() is null or not core.has_org_permission(p_organization_id,'procurement.order.approve') then raise exception 'Sem permissão.' using errcode='42501'; end if;
 if p_decision not in ('approve','reject') then raise exception 'Decisão inválida.' using errcode='22023'; end if;
 select * into o from hospital.procurement_orders where id=p_order_id and organization_id=p_organization_id for update;
 if not found or o.status<>'draft' then raise exception 'Encomenda indisponível.' using errcode='55000'; end if;
 s:=case when p_decision='approve' then 'issued' else 'cancelled' end;
 update hospital.procurement_orders set status=s,approved_by=case when s='issued' then auth.uid() end,approved_at=case when s='issued' then now() end,issued_at=case when s='issued' then now() end,notes=coalesce(p_note,notes),updated_at=now() where id=o.id;
 insert into hospital.procurement_events(organization_id,facility_id,entity_type,entity_id,event_type,previous_status,new_status,event_note) values(o.organization_id,o.facility_id,'order',o.id,s,o.status,s,p_note);
 return jsonb_build_object('id',o.id,'order_number',o.order_number,'status',s);
end $$;
revoke all on function public.api_approve_procurement_order(uuid,uuid,text,text) from public,anon;
grant execute on function public.api_approve_procurement_order(uuid,uuid,text,text) to authenticated;

create or replace function public.api_receive_procurement_order(p_organization_id uuid,p_order_id uuid,p_delivery_note_reference text,p_notes text,p_items jsonb)
returns jsonb language plpgsql security invoker set search_path=pg_catalog,public,hospital,core as $$
declare o hospital.procurement_orders%rowtype; rec hospital.procurement_receipts%rowtype; x jsonb; oi hospital.procurement_order_items%rowtype; qty numeric; pending boolean;
begin
 if auth.uid() is null or not core.has_org_permission(p_organization_id,'procurement.receipt.manage') then raise exception 'Sem permissão.' using errcode='42501'; end if;
 select * into o from hospital.procurement_orders where id=p_order_id and organization_id=p_organization_id for update;
 if not found or o.status not in ('issued','partially_received') then raise exception 'Encomenda não disponível para recepção.' using errcode='55000'; end if;
 if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'Recepção sem linhas.' using errcode='22023'; end if;
 insert into hospital.procurement_receipts(organization_id,facility_id,order_id,status,delivery_note_reference,notes,received_by) values(p_organization_id,o.facility_id,o.id,'confirmed',p_delivery_note_reference,p_notes,auth.uid()) returning * into rec;
 for x in select value from jsonb_array_elements(p_items) loop
  select * into oi from hospital.procurement_order_items where id=(x->>'order_item_id')::uuid and order_id=o.id and organization_id=p_organization_id for update;
  if not found then raise exception 'Linha de encomenda inválida.' using errcode='23503'; end if;
  qty:=(x->>'quantity_received')::numeric;
  if qty<=0 or qty>oi.quantity_ordered-oi.quantity_received then raise exception 'Quantidade superior ao saldo pendente.' using errcode='22023'; end if;
  if coalesce(x->>'condition','good') not in ('good','damaged','incomplete','rejected') then raise exception 'Condição inválida.' using errcode='22023'; end if;
  update hospital.procurement_order_items set quantity_received=quantity_received+qty where id=oi.id;
  insert into hospital.procurement_receipt_items(organization_id,facility_id,receipt_id,order_item_id,quantity_received,condition,notes) values(p_organization_id,o.facility_id,rec.id,oi.id,qty,coalesce(x->>'condition','good'),x->>'notes');
 end loop;
 select exists(select 1 from hospital.procurement_order_items where order_id=o.id and quantity_received<quantity_ordered) into pending;
 update hospital.procurement_orders set status=case when pending then 'partially_received' else 'received' end,updated_at=now() where id=o.id;
 insert into hospital.procurement_events(organization_id,facility_id,entity_type,entity_id,event_type,new_status,event_note) values(p_organization_id,o.facility_id,'receipt',rec.id,'confirmed','confirmed',p_notes);
 return jsonb_build_object('id',rec.id,'receipt_number',rec.receipt_number,'order_status',case when pending then 'partially_received' else 'received' end);
end $$;
revoke all on function public.api_receive_procurement_order(uuid,uuid,text,text,jsonb) from public,anon;
grant execute on function public.api_receive_procurement_order(uuid,uuid,text,text,jsonb) to authenticated;
