create or replace function public.api_create_procurement_requisition_multi(
 p_organization_id uuid,p_facility_id uuid,p_department_id uuid,p_request_type text,
 p_title text,p_justification text,p_priority text,p_needed_by date,p_currency_code text,
 p_items jsonb,p_cost_center text default null,p_notes text default null
) returns jsonb language plpgsql security invoker
set search_path=pg_catalog,public,hospital,core as $$
declare v_req hospital.procurement_requisitions%rowtype; v_item jsonb; v_line integer:=0; v_total numeric(18,2):=0; v_qty numeric; v_cost numeric; v_description text;
begin
 if auth.uid() is null then raise exception 'Sessão autenticada obrigatória.' using errcode='42501'; end if;
 if not core.has_org_permission(p_organization_id,'procurement.requisition.create') then raise exception 'Sem permissão para criar requisições de compra.' using errcode='42501'; end if;
 if not core.has_facility_department_access(p_organization_id,p_facility_id,p_department_id) then raise exception 'Unidade ou departamento fora do âmbito de acesso.' using errcode='42501'; end if;
 if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)<1 or jsonb_array_length(p_items)>100 then raise exception 'A requisição deve conter entre 1 e 100 linhas.' using errcode='22023'; end if;
 for v_item in select value from jsonb_array_elements(p_items) loop
  v_description:=nullif(trim(v_item->>'item_description'),''); v_qty:=nullif(v_item->>'quantity','')::numeric; v_cost:=nullif(v_item->>'estimated_unit_cost','')::numeric;
  if v_description is null or length(v_description)>240 or v_qty is null or v_qty<=0 or v_cost is null or v_cost<0 then raise exception 'Descrição, quantidade ou custo inválido na linha %.',v_line+1 using errcode='22023'; end if;
  v_line:=v_line+1; v_total:=v_total+round(v_qty*v_cost,2);
 end loop;
 insert into hospital.procurement_requisitions(organization_id,facility_id,department_id,requester_user_id,request_type,title,justification,priority,status,needed_by,currency_code,estimated_total,cost_center,notes,submitted_at,created_by)
 values(p_organization_id,p_facility_id,p_department_id,auth.uid(),p_request_type,p_title,p_justification,p_priority,'submitted',p_needed_by,p_currency_code,round(v_total,2),p_cost_center,p_notes,now(),auth.uid()) returning * into v_req;
 v_line:=0;
 for v_item in select value from jsonb_array_elements(p_items) loop
  v_line:=v_line+1;
  insert into hospital.procurement_requisition_items(organization_id,facility_id,requisition_id,line_number,item_description,item_category,specification,quantity,unit_of_measure,estimated_unit_cost)
  values(p_organization_id,p_facility_id,v_req.id,v_line,trim(v_item->>'item_description'),coalesce(nullif(v_item->>'item_category',''),'general'),nullif(v_item->>'specification',''),(v_item->>'quantity')::numeric,coalesce(nullif(v_item->>'unit_of_measure',''),'un'),(v_item->>'estimated_unit_cost')::numeric);
 end loop;
 insert into hospital.procurement_events(organization_id,facility_id,entity_type,entity_id,event_type,new_status,event_note,actor_user_id,metadata)
 values(p_organization_id,p_facility_id,'requisition',v_req.id,'submitted','submitted','Requisição submetida pelo requerente.',auth.uid(),jsonb_build_object('line_count',v_line));
 return jsonb_build_object('id',v_req.id,'request_code',v_req.request_code,'status',v_req.status,'estimated_total',v_req.estimated_total,'line_count',v_line);
end $$;
revoke all on function public.api_create_procurement_requisition_multi(uuid,uuid,uuid,text,text,text,text,date,text,jsonb,text,text) from public,anon;
grant execute on function public.api_create_procurement_requisition_multi(uuid,uuid,uuid,text,text,text,text,date,text,jsonb,text,text) to authenticated;