-- OT-020A — require parameter-bound idempotency for stock issues.
-- Replaces the foundation RPC without changing tables or stock balances.
CREATE OR REPLACE FUNCTION public.api_general_stock_issue(
 p_organization_id uuid,p_lot_id uuid,p_quantity numeric,p_reason text,
 p_requisition_item_id uuid DEFAULT NULL,p_idempotency_key text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=pg_catalog,public,hospital,core
AS $$
DECLARE
 l hospital.general_stock_lots%rowtype;
 m hospital.general_stock_movements%rowtype;
 ri hospital.general_stock_requisition_items%rowtype;
 rq hospital.general_stock_requisitions%rowtype;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTHENTICATION_REQUIRED' USING errcode='28000'; END IF;
 IF NOT core.password_rotation_access_allowed() THEN RAISE EXCEPTION 'PASSWORD_UPDATE_REQUIRED' USING errcode='42501'; END IF;
 IF auth.uid() IS NULL OR NOT core.has_org_permission(p_organization_id,'inventory.general.issue.manage') THEN
  RAISE EXCEPTION 'Sem permissao para saida de stock.' USING errcode='42501';
 END IF;
 IF p_requisition_item_id IS NULL THEN
  RAISE EXCEPTION 'Toda a saida deve estar associada a uma requisicao aprovada.' USING errcode='22023';
 END IF;
 IF p_quantity IS NULL OR p_quantity<=0 OR length(trim(coalesce(p_reason,'')))<3 THEN
  RAISE EXCEPTION 'Quantidade e motivo validos sao obrigatorios.' USING errcode='22023';
 END IF;
 IF nullif(trim(coalesce(p_idempotency_key,'')),'') IS NULL
    OR p_idempotency_key !~ '^[A-Za-z0-9._:-]{8,120}$' THEN
  RAISE EXCEPTION 'Chave de idempotencia obrigatoria e invalida.' USING errcode='22023';
 END IF;

 SELECT * INTO m
 FROM hospital.general_stock_movements
 WHERE organization_id=p_organization_id AND idempotency_key=p_idempotency_key;
 IF FOUND THEN
  IF m.movement_type<>'issue'
     OR m.lot_id<>p_lot_id
     OR m.source_type<>'requisition'
     OR m.source_id<>p_requisition_item_id
     OR m.quantity_delta<>-p_quantity
     OR m.reason IS DISTINCT FROM trim(p_reason) THEN
   RAISE EXCEPTION 'A chave de idempotencia ja foi usada com parametros diferentes.' USING errcode='22023';
  END IF;
  IF NOT core.has_facility_department_access(p_organization_id,m.facility_id,
     (SELECT department_id FROM hospital.general_stock_locations WHERE id=m.location_id AND organization_id=p_organization_id)) THEN
   RAISE EXCEPTION 'Operacao fora do ambito de acesso.' USING errcode='42501';
  END IF;
  RETURN jsonb_build_object('movement_id',m.id,'status','already_processed');
 END IF;

 SELECT * INTO l FROM hospital.general_stock_lots
 WHERE id=p_lot_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND OR l.status<>'available'
    OR l.quantity_on_hand-l.quantity_reserved-l.quantity_quarantine<p_quantity THEN
  RAISE EXCEPTION 'Lote indisponivel ou saldo insuficiente.' USING errcode='55000';
 END IF;
 IF l.expiry_date IS NOT NULL AND l.expiry_date<current_date THEN
  RAISE EXCEPTION 'Lote expirado nao pode ser movimentado.' USING errcode='55000';
 END IF;

 SELECT * INTO ri FROM hospital.general_stock_requisition_items
 WHERE id=p_requisition_item_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND OR ri.item_id<>l.item_id OR ri.facility_id<>l.facility_id
    OR ri.quantity_approved-ri.quantity_fulfilled<p_quantity THEN
  RAISE EXCEPTION 'Linha de requisicao invalida ou quantidade superior a aprovada.' USING errcode='55000';
 END IF;
 SELECT * INTO rq FROM hospital.general_stock_requisitions
 WHERE id=ri.requisition_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND OR rq.status NOT IN ('approved','partially_fulfilled')
    OR NOT core.has_facility_department_access(p_organization_id,rq.facility_id,rq.department_id) THEN
  RAISE EXCEPTION 'A requisicao nao esta aprovada ou fora do ambito de acesso.' USING errcode='42501';
 END IF;

 UPDATE hospital.general_stock_lots
 SET quantity_on_hand=quantity_on_hand-p_quantity,
     status=CASE WHEN quantity_on_hand-p_quantity=0 THEN 'depleted' ELSE status END,
     updated_at=now()
 WHERE id=l.id;
 UPDATE hospital.general_stock_requisition_items
 SET quantity_fulfilled=quantity_fulfilled+p_quantity WHERE id=ri.id;
 UPDATE hospital.general_stock_requisitions
 SET status=CASE WHEN NOT EXISTS(
       SELECT 1 FROM hospital.general_stock_requisition_items x
       WHERE x.requisition_id=rq.id AND x.organization_id=p_organization_id
         AND x.quantity_fulfilled<x.quantity_approved
     ) THEN 'fulfilled' ELSE 'partially_fulfilled' END,
     updated_at=now()
 WHERE id=rq.id;

 INSERT INTO hospital.general_stock_movements(
  organization_id,facility_id,item_id,lot_id,location_id,movement_type,quantity_delta,
  unit_cost,source_type,source_id,source_line_id,idempotency_key,reason
 ) VALUES(
  l.organization_id,l.facility_id,l.item_id,l.id,l.location_id,'issue',-p_quantity,
  l.unit_cost,'requisition',p_requisition_item_id,p_requisition_item_id,p_idempotency_key,trim(p_reason)
 ) RETURNING * INTO m;

 RETURN jsonb_build_object('movement_id',m.id,'lot_id',l.id,'quantity_issued',p_quantity,'status','issued');
END $$;

REVOKE ALL ON FUNCTION public.api_general_stock_issue(uuid,uuid,numeric,text,uuid,text) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_issue(uuid,uuid,numeric,text,uuid,text) TO authenticated;
