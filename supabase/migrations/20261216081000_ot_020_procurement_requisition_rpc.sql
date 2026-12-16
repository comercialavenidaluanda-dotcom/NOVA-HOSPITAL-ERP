-- OT-020 operational RPC: atomically submit a requisition with its first line item and event.
BEGIN;
DROP POLICY IF EXISTS procurement_events_insert ON hospital.procurement_events;
CREATE POLICY procurement_events_insert ON hospital.procurement_events FOR INSERT TO authenticated
WITH CHECK (
 core.has_org_permission(organization_id,'procurement.requisition.manage')
 OR core.has_org_permission(organization_id,'procurement.order.manage')
 OR core.has_org_permission(organization_id,'procurement.receipt.manage')
 OR (entity_type='requisition' AND core.has_org_permission(organization_id,'procurement.requisition.create'))
);

CREATE OR REPLACE FUNCTION public.api_create_procurement_requisition(
 p_organization_id uuid,
 p_facility_id uuid,
 p_department_id uuid,
 p_request_type text,
 p_title text,
 p_justification text,
 p_priority text,
 p_needed_by date,
 p_currency_code text,
 p_item_description text,
 p_item_category text,
 p_specification text,
 p_quantity numeric,
 p_unit_of_measure text,
 p_estimated_unit_cost numeric,
 p_cost_center text DEFAULT NULL,
 p_notes text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public, hospital, core
AS $$
DECLARE
 v_req hospital.procurement_requisitions%ROWTYPE;
 v_total numeric(18,2);
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Sessão autenticada obrigatória.' USING ERRCODE='42501'; END IF;
 IF NOT core.has_org_permission(p_organization_id,'procurement.requisition.create') THEN
   RAISE EXCEPTION 'Sem permissão para criar requisições de compra.' USING ERRCODE='42501';
 END IF;
 IF NOT core.has_facility_department_access(p_organization_id,p_facility_id,p_department_id) THEN
   RAISE EXCEPTION 'Unidade ou departamento fora do âmbito de acesso.' USING ERRCODE='42501';
 END IF;
 IF p_quantity IS NULL OR p_quantity<=0 OR p_estimated_unit_cost IS NULL OR p_estimated_unit_cost<0 THEN
   RAISE EXCEPTION 'Quantidade ou custo estimado inválido.' USING ERRCODE='22023';
 END IF;
 v_total:=round(p_quantity*p_estimated_unit_cost,2);
 INSERT INTO hospital.procurement_requisitions(
  organization_id,facility_id,department_id,requester_user_id,request_type,title,justification,
  priority,status,needed_by,currency_code,estimated_total,cost_center,notes,submitted_at,created_by
 ) VALUES (
  p_organization_id,p_facility_id,p_department_id,auth.uid(),p_request_type,p_title,p_justification,
  p_priority,'submitted',p_needed_by,p_currency_code,v_total,p_cost_center,p_notes,now(),auth.uid()
 ) RETURNING * INTO v_req;
 INSERT INTO hospital.procurement_requisition_items(
  organization_id,facility_id,requisition_id,line_number,item_description,item_category,specification,
  quantity,unit_of_measure,estimated_unit_cost
 ) VALUES (
  p_organization_id,p_facility_id,v_req.id,1,p_item_description,p_item_category,p_specification,
  p_quantity,p_unit_of_measure,p_estimated_unit_cost
 );
 INSERT INTO hospital.procurement_events(
  organization_id,facility_id,entity_type,entity_id,event_type,new_status,event_note,actor_user_id
 ) VALUES (
  p_organization_id,p_facility_id,'requisition',v_req.id,'submitted','submitted',
  'Requisição submetida pelo requerente.',auth.uid()
 );
 RETURN jsonb_build_object('id',v_req.id,'request_code',v_req.request_code,'status',v_req.status,'estimated_total',v_req.estimated_total);
END;
$$;
REVOKE ALL ON FUNCTION public.api_create_procurement_requisition(uuid,uuid,uuid,text,text,text,text,date,text,text,text,text,numeric,text,numeric,text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.api_create_procurement_requisition(uuid,uuid,uuid,text,text,text,text,date,text,text,text,text,numeric,text,numeric,text,text) TO authenticated;
COMMIT;