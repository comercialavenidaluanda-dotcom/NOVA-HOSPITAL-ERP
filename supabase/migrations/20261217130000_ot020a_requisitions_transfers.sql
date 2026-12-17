-- OT-020A extension: controlled requisition lifecycle and inter-warehouse transfers.
-- Additive only. Depends on the foundation migration in PR #65.
BEGIN;

INSERT INTO core.permissions(permission_code,domain,description) VALUES
 ('inventory.general.transfer.manage','inventory','Criar, aprovar, expedir e receber transferencias entre armazens.'),
 ('inventory.general.stocktake.manage','inventory','Registar e aprovar contagens fisicas do Armazem Geral.')
ON CONFLICT (permission_code) DO NOTHING;

-- Requisition lifecycle is performed through RPCs so status and quantities cannot be
-- promoted by a direct table update. Existing RLS remains in force.
CREATE OR REPLACE FUNCTION public.api_general_stock_submit_requisition(
 p_organization_id uuid,p_requisition_id uuid
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,hospital,core AS $$
DECLARE rq hospital.general_stock_requisitions%rowtype; n integer;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Sessao obrigatoria.' USING errcode='42501'; END IF;
 SELECT * INTO rq FROM hospital.general_stock_requisitions
 WHERE id=p_requisition_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Requisicao nao encontrada.' USING errcode='P0002'; END IF;
 IF rq.requested_by<>auth.uid() OR NOT core.has_org_permission(p_organization_id,'inventory.general.requisition.create')
 OR NOT core.has_facility_department_access(p_organization_id,rq.facility_id,rq.department_id) THEN
  RAISE EXCEPTION 'Sem permissao para submeter esta requisicao.' USING errcode='42501';
 END IF;
 IF rq.status<>'draft' THEN RAISE EXCEPTION 'Apenas requisicoes em rascunho podem ser submetidas.' USING errcode='55000'; END IF;
 SELECT count(*) INTO n FROM hospital.general_stock_requisition_items
 WHERE requisition_id=rq.id AND organization_id=p_organization_id AND quantity_requested>0;
 IF n=0 THEN RAISE EXCEPTION 'Adicione pelo menos um artigo antes de submeter.' USING errcode='22023'; END IF;
 UPDATE hospital.general_stock_requisitions SET status='submitted',updated_at=now()
 WHERE id=rq.id;
 RETURN jsonb_build_object('requisition_id',rq.id,'status','submitted');
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_submit_requisition(uuid,uuid) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_submit_requisition(uuid,uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.api_general_stock_review_requisition(
 p_organization_id uuid,p_requisition_id uuid,p_decision text,p_lines jsonb DEFAULT '[]'::jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,hospital,core AS $$
DECLARE rq hospital.general_stock_requisitions%rowtype; x jsonb; ri hospital.general_stock_requisition_items%rowtype;
 v_qty numeric; n integer:=0;
BEGIN
 IF auth.uid() IS NULL OR NOT core.has_org_permission(p_organization_id,'inventory.general.requisition.approve') THEN
  RAISE EXCEPTION 'Sem permissao para rever requisicoes.' USING errcode='42501';
 END IF;
 IF p_decision NOT IN ('approve','reject') THEN RAISE EXCEPTION 'Decisao invalida.' USING errcode='22023'; END IF;
 SELECT * INTO rq FROM hospital.general_stock_requisitions
 WHERE id=p_requisition_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND OR rq.status<>'submitted' THEN RAISE EXCEPTION 'A requisicao nao existe ou nao esta submetida.' USING errcode='55000'; END IF;
 IF NOT core.has_facility_department_access(p_organization_id,rq.facility_id,rq.department_id) THEN
  RAISE EXCEPTION 'Sem acesso a unidade/departamento.' USING errcode='42501';
 END IF;
 IF p_decision='reject' THEN
  UPDATE hospital.general_stock_requisitions SET status='rejected',approved_by=auth.uid(),approved_at=now(),updated_at=now()
  WHERE id=rq.id;
  RETURN jsonb_build_object('requisition_id',rq.id,'status','rejected');
 END IF;
 IF jsonb_typeof(p_lines)<>'array' OR jsonb_array_length(p_lines)=0 THEN
  RAISE EXCEPTION 'Indique as quantidades aprovadas por linha.' USING errcode='22023';
 END IF;
 FOR x IN SELECT value FROM jsonb_array_elements(p_lines) LOOP
  SELECT * INTO ri FROM hospital.general_stock_requisition_items
  WHERE id=(x->>'item_id')::uuid AND requisition_id=rq.id AND organization_id=p_organization_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Linha de requisicao invalida.' USING errcode='22023'; END IF;
  v_qty:=(x->>'quantity_approved')::numeric;
  IF v_qty<0 OR v_qty>ri.quantity_requested THEN RAISE EXCEPTION 'Quantidade aprovada fora do intervalo pedido.' USING errcode='22023'; END IF;
  UPDATE hospital.general_stock_requisition_items SET quantity_approved=v_qty WHERE id=ri.id;
  n:=n+1;
 END LOOP;
 IF n<>(SELECT count(*) FROM hospital.general_stock_requisition_items WHERE requisition_id=rq.id AND organization_id=p_organization_id) THEN
  RAISE EXCEPTION 'A decisao deve abranger todas as linhas da requisicao.' USING errcode='22023';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM hospital.general_stock_requisition_items WHERE requisition_id=rq.id AND organization_id=p_organization_id AND quantity_approved>0) THEN
  RAISE EXCEPTION 'Aprovacao deve conter pelo menos uma quantidade positiva.' USING errcode='22023';
 END IF;
 UPDATE hospital.general_stock_requisitions SET status='approved',approved_by=auth.uid(),approved_at=now(),updated_at=now()
 WHERE id=rq.id;
 RETURN jsonb_build_object('requisition_id',rq.id,'status','approved','reviewed_lines',n);
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_review_requisition(uuid,uuid,text,jsonb) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_review_requisition(uuid,uuid,text,jsonb) TO authenticated;

-- Transfer records preserve the source lot and the destination location. Dispatch
-- reduces source stock; receipt creates destination stock. No stock is created at draft.
CREATE TABLE IF NOT EXISTS hospital.general_stock_transfers (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL,
 facility_id uuid NOT NULL,
 transfer_number text NOT NULL,
 source_location_id uuid NOT NULL,
 destination_location_id uuid NOT NULL,
 status text NOT NULL DEFAULT 'draft'
  CHECK(status IN ('draft','submitted','approved','dispatched','received','rejected','cancelled')),
 reason text NOT NULL CHECK(length(trim(reason))>=3),
 requested_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 approved_by uuid REFERENCES auth.users(id),
 approved_at timestamptz,
 dispatched_by uuid REFERENCES auth.users(id),
 dispatched_at timestamptz,
 received_by uuid REFERENCES auth.users(id),
 received_at timestamptz,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 CONSTRAINT general_stock_transfers_org_number_uk UNIQUE(organization_id,transfer_number),
 CONSTRAINT general_stock_transfers_id_org_facility_uk UNIQUE(id,organization_id,facility_id),
 CONSTRAINT general_stock_transfers_source_fk FOREIGN KEY(source_location_id,organization_id,facility_id)
  REFERENCES hospital.general_stock_locations(id,organization_id,facility_id) ON DELETE RESTRICT,
 CONSTRAINT general_stock_transfers_destination_fk FOREIGN KEY(destination_location_id,organization_id,facility_id)
  REFERENCES hospital.general_stock_locations(id,organization_id,facility_id) ON DELETE RESTRICT,
 CONSTRAINT general_stock_transfers_different_locations_ck CHECK(source_location_id<>destination_location_id)
);

CREATE TABLE IF NOT EXISTS hospital.general_stock_transfer_items (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL,
 facility_id uuid NOT NULL,
 transfer_id uuid NOT NULL,
 source_lot_id uuid NOT NULL,
 item_id uuid NOT NULL,
 quantity_requested numeric(18,3) NOT NULL CHECK(quantity_requested>0),
 quantity_approved numeric(18,3) NOT NULL DEFAULT 0 CHECK(quantity_approved>=0 AND quantity_approved<=quantity_requested),
 quantity_received numeric(18,3) NOT NULL DEFAULT 0 CHECK(quantity_received>=0 AND quantity_received<=quantity_approved),
 unit_cost numeric(18,2) NOT NULL DEFAULT 0 CHECK(unit_cost>=0),
 created_at timestamptz NOT NULL DEFAULT now(),
 CONSTRAINT general_stock_transfer_items_transfer_fk FOREIGN KEY(transfer_id,organization_id,facility_id)
  REFERENCES hospital.general_stock_transfers(id,organization_id,facility_id) ON DELETE RESTRICT,
 CONSTRAINT general_stock_transfer_items_lot_fk FOREIGN KEY(source_lot_id,organization_id,facility_id)
  REFERENCES hospital.general_stock_lots(id,organization_id,facility_id) ON DELETE RESTRICT,
 CONSTRAINT general_stock_transfer_items_item_fk FOREIGN KEY(item_id,organization_id)
  REFERENCES hospital.general_stock_items(id,organization_id) ON DELETE RESTRICT
);

ALTER TABLE hospital.general_stock_transfers ENABLE ROW LEVEL SECURITY;
ALTER TABLE hospital.general_stock_transfers FORCE ROW LEVEL SECURITY;
ALTER TABLE hospital.general_stock_transfer_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE hospital.general_stock_transfer_items FORCE ROW LEVEL SECURITY;
CREATE POLICY general_stock_transfers_read ON hospital.general_stock_transfers FOR SELECT TO authenticated
 USING(core.has_org_permission(organization_id,'inventory.general.read') OR core.has_org_permission(organization_id,'inventory.general.transfer.manage'));
CREATE POLICY general_stock_transfers_insert ON hospital.general_stock_transfers FOR INSERT TO authenticated
 WITH CHECK(requested_by=auth.uid() AND core.has_org_permission(organization_id,'inventory.general.transfer.manage')
 AND core.has_facility_department_access(organization_id,facility_id,NULL));
CREATE POLICY general_stock_transfers_update ON hospital.general_stock_transfers FOR UPDATE TO authenticated
 USING(core.has_org_permission(organization_id,'inventory.general.transfer.manage'))
 WITH CHECK(core.has_org_permission(organization_id,'inventory.general.transfer.manage'));
CREATE POLICY general_stock_transfer_items_read ON hospital.general_stock_transfer_items FOR SELECT TO authenticated
 USING(core.has_org_permission(organization_id,'inventory.general.read') OR core.has_org_permission(organization_id,'inventory.general.transfer.manage'));
CREATE POLICY general_stock_transfer_items_manage ON hospital.general_stock_transfer_items FOR ALL TO authenticated
 USING(core.has_org_permission(organization_id,'inventory.general.transfer.manage'))
 WITH CHECK(core.has_org_permission(organization_id,'inventory.general.transfer.manage'));
REVOKE ALL ON hospital.general_stock_transfers,hospital.general_stock_transfer_items FROM anon;
GRANT SELECT,INSERT,UPDATE ON hospital.general_stock_transfers,hospital.general_stock_transfer_items TO authenticated;

CREATE OR REPLACE FUNCTION public.api_general_stock_submit_transfer(
 p_organization_id uuid,p_transfer_id uuid
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,hospital,core AS $$
DECLARE t hospital.general_stock_transfers%rowtype; n integer;
BEGIN
 IF auth.uid() IS NULL OR NOT core.has_org_permission(p_organization_id,'inventory.general.transfer.manage') THEN
  RAISE EXCEPTION 'Sem permissao para submeter transferencias.' USING errcode='42501';
 END IF;
 SELECT * INTO t FROM hospital.general_stock_transfers WHERE id=p_transfer_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND OR t.status<>'draft' THEN RAISE EXCEPTION 'Transferencia inexistente ou fora de rascunho.' USING errcode='55000'; END IF;
 IF NOT core.has_facility_department_access(p_organization_id,t.facility_id,NULL) THEN RAISE EXCEPTION 'Sem acesso a unidade.' USING errcode='42501'; END IF;
 SELECT count(*) INTO n FROM hospital.general_stock_transfer_items WHERE transfer_id=t.id AND organization_id=p_organization_id;
 IF n=0 THEN RAISE EXCEPTION 'Adicione artigos antes de submeter.' USING errcode='22023'; END IF;
 IF EXISTS(SELECT 1 FROM hospital.general_stock_transfer_items i JOIN hospital.general_stock_lots l ON l.id=i.source_lot_id
  WHERE i.transfer_id=t.id AND i.organization_id=p_organization_id AND
  (l.location_id<>t.source_location_id OR l.item_id<>i.item_id OR l.status<>'available' OR l.expiry_date<current_date)) THEN
  RAISE EXCEPTION 'Lote de origem invalido, expirado ou fora do armazem de origem.' USING errcode='55000';
 END IF;
 UPDATE hospital.general_stock_transfers SET status='submitted',updated_at=now() WHERE id=t.id;
 RETURN jsonb_build_object('transfer_id',t.id,'status','submitted','lines',n);
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_submit_transfer(uuid,uuid) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_submit_transfer(uuid,uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.api_general_stock_review_transfer(
 p_organization_id uuid,p_transfer_id uuid,p_decision text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,hospital,core AS $$
DECLARE t hospital.general_stock_transfers%rowtype; i hospital.general_stock_transfer_items%rowtype; l hospital.general_stock_lots%rowtype;
BEGIN
 IF auth.uid() IS NULL OR NOT core.has_org_permission(p_organization_id,'inventory.general.transfer.manage') THEN
  RAISE EXCEPTION 'Sem permissao para rever transferencias.' USING errcode='42501';
 END IF;
 IF p_decision NOT IN ('approve','reject') THEN RAISE EXCEPTION 'Decisao invalida.' USING errcode='22023'; END IF;
 SELECT * INTO t FROM hospital.general_stock_transfers WHERE id=p_transfer_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND OR t.status<>'submitted' THEN RAISE EXCEPTION 'Transferencia nao submetida.' USING errcode='55000'; END IF;
 IF NOT core.has_facility_department_access(p_organization_id,t.facility_id,NULL) THEN RAISE EXCEPTION 'Sem acesso a unidade.' USING errcode='42501'; END IF;
 IF p_decision='reject' THEN
  UPDATE hospital.general_stock_transfers SET status='rejected',approved_by=auth.uid(),approved_at=now(),updated_at=now() WHERE id=t.id;
  RETURN jsonb_build_object('transfer_id',t.id,'status','rejected');
 END IF;
 FOR i IN SELECT * FROM hospital.general_stock_transfer_items WHERE transfer_id=t.id AND organization_id=p_organization_id FOR UPDATE LOOP
  SELECT * INTO l FROM hospital.general_stock_lots WHERE id=i.source_lot_id AND organization_id=p_organization_id FOR UPDATE;
  IF NOT FOUND OR l.location_id<>t.source_location_id OR l.quantity_on_hand-l.quantity_reserved-l.quantity_quarantine<i.quantity_requested
   OR l.status<>'available' OR (l.expiry_date IS NOT NULL AND l.expiry_date<current_date) THEN
   RAISE EXCEPTION 'Saldo insuficiente ou lote indisponivel para transferencia.' USING errcode='55000';
  END IF;
  UPDATE hospital.general_stock_transfer_items SET quantity_approved=quantity_requested,unit_cost=l.unit_cost WHERE id=i.id;
 END LOOP;
 UPDATE hospital.general_stock_transfers SET status='approved',approved_by=auth.uid(),approved_at=now(),updated_at=now() WHERE id=t.id;
 RETURN jsonb_build_object('transfer_id',t.id,'status','approved');
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_review_transfer(uuid,uuid,text) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_review_transfer(uuid,uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.api_general_stock_dispatch_transfer(
 p_organization_id uuid,p_transfer_id uuid,p_idempotency_key text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,hospital,core AS $$
DECLARE t hospital.general_stock_transfers%rowtype; i hospital.general_stock_transfer_items%rowtype; l hospital.general_stock_lots%rowtype;
BEGIN
 IF auth.uid() IS NULL OR NOT core.has_org_permission(p_organization_id,'inventory.general.transfer.manage') THEN
  RAISE EXCEPTION 'Sem permissao para expedir transferencias.' USING errcode='42501';
 END IF;
 IF nullif(trim(p_idempotency_key),'') IS NULL THEN RAISE EXCEPTION 'Chave de idempotencia obrigatoria.' USING errcode='22023'; END IF;
 IF p_idempotency_key !~ '^[A-Za-z0-9._:-]{8,120} IF EXISTS(SELECT 1 FROM hospital.general_stock_movements WHERE organization_id=p_organization_id AND idempotency_key LIKE p_idempotency_key||':%') THEN
  RETURN jsonb_build_object('transfer_id',p_transfer_id,'status','already_processed');
 END IF;
 SELECT * INTO t FROM hospital.general_stock_transfers WHERE id=p_transfer_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND OR t.status<>'approved' THEN RAISE EXCEPTION 'Transferencia nao aprovada.' USING errcode='55000'; END IF;
 IF NOT core.has_facility_department_access(p_organization_id,t.facility_id,NULL) THEN RAISE EXCEPTION 'Sem acesso a unidade.' USING errcode='42501'; END IF;
 FOR i IN SELECT * FROM hospital.general_stock_transfer_items WHERE transfer_id=t.id AND organization_id=p_organization_id FOR UPDATE LOOP
  SELECT * INTO l FROM hospital.general_stock_lots WHERE id=i.source_lot_id AND organization_id=p_organization_id FOR UPDATE;
  IF l.location_id<>t.source_location_id OR l.quantity_on_hand-l.quantity_reserved-l.quantity_quarantine<i.quantity_approved THEN
   RAISE EXCEPTION 'Saldo alterado; revalide a transferencia.' USING errcode='55000';
  END IF;
  UPDATE hospital.general_stock_lots SET quantity_on_hand=quantity_on_hand-i.quantity_approved,
   status=CASE WHEN quantity_on_hand-i.quantity_approved=0 THEN 'depleted' ELSE status END,updated_at=now() WHERE id=l.id;
  INSERT INTO hospital.general_stock_movements(organization_id,facility_id,item_id,lot_id,location_id,movement_type,quantity_delta,unit_cost,source_type,source_id,source_line_id,idempotency_key,reason)
  VALUES(p_organization_id,t.facility_id,i.item_id,l.id,t.source_location_id,'transfer_out',-i.quantity_approved,l.unit_cost,'general_stock_transfer',t.id,i.id,p_idempotency_key||':'||i.id::text,'Expedicao de transferencia.');
 END LOOP;
 UPDATE hospital.general_stock_transfers SET status='dispatched',dispatched_by=auth.uid(),dispatched_at=now(),updated_at=now() WHERE id=t.id;
 RETURN jsonb_build_object('transfer_id',t.id,'status','dispatched');
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_dispatch_transfer(uuid,uuid,text) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_dispatch_transfer(uuid,uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.api_general_stock_receive_transfer(
 p_organization_id uuid,p_transfer_id uuid,p_idempotency_key text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,hospital,core AS $$
DECLARE t hospital.general_stock_transfers%rowtype; i hospital.general_stock_transfer_items%rowtype; l hospital.general_stock_lots%rowtype; new_lot uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT core.has_org_permission(p_organization_id,'inventory.general.transfer.manage') THEN
  RAISE EXCEPTION 'Sem permissao para receber transferencias.' USING errcode='42501';
 END IF;
 IF nullif(trim(p_idempotency_key),'') IS NULL THEN RAISE EXCEPTION 'Chave de idempotencia obrigatoria.' USING errcode='22023'; END IF;
 IF EXISTS(SELECT 1 FROM hospital.general_stock_movements WHERE organization_id=p_organization_id AND idempotency_key LIKE p_idempotency_key||':%') THEN
  RETURN jsonb_build_object('transfer_id',p_transfer_id,'status','already_processed');
 END IF;
 SELECT * INTO t FROM hospital.general_stock_transfers WHERE id=p_transfer_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND OR t.status<>'dispatched' THEN RAISE EXCEPTION 'Transferencia nao expedida ou ja recebida.' USING errcode='55000'; END IF;
 IF NOT core.has_facility_department_access(p_organization_id,t.facility_id,NULL) THEN RAISE EXCEPTION 'Sem acesso a unidade.' USING errcode='42501'; END IF;
 FOR i IN SELECT * FROM hospital.general_stock_transfer_items WHERE transfer_id=t.id AND organization_id=p_organization_id FOR UPDATE LOOP
  SELECT * INTO l FROM hospital.general_stock_lots WHERE id=i.source_lot_id AND organization_id=p_organization_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Lote de origem nao encontrado durante a recepcao.' USING errcode='P0002'; END IF;
  INSERT INTO hospital.general_stock_lots(organization_id,facility_id,item_id,location_id,lot_number,expiry_date,quantity_on_hand,unit_cost,currency_code,status)
  VALUES(p_organization_id,t.facility_id,i.item_id,t.destination_location_id,l.lot_number,l.expiry_date,i.quantity_approved,i.unit_cost,l.currency_code,'available')
  RETURNING id INTO new_lot;
  UPDATE hospital.general_stock_transfer_items SET quantity_received=quantity_approved WHERE id=i.id;
  INSERT INTO hospital.general_stock_movements(organization_id,facility_id,item_id,lot_id,location_id,movement_type,quantity_delta,unit_cost,source_type,source_id,source_line_id,idempotency_key,reason)
  VALUES(p_organization_id,t.facility_id,i.item_id,new_lot,t.destination_location_id,'transfer_in',i.quantity_approved,i.unit_cost,'general_stock_transfer',t.id,i.id,p_idempotency_key||':'||i.id::text,'Recepcao de transferencia.');
 END LOOP;
 UPDATE hospital.general_stock_transfers SET status='received',received_by=auth.uid(),received_at=now(),updated_at=now() WHERE id=t.id;
 RETURN jsonb_build_object('transfer_id',t.id,'status','received');
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_receive_transfer(uuid,uuid,text) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_receive_transfer(uuid,uuid,text) TO authenticated;


-- Lock transfer rows to RPC-only state transitions. Draft creation and line insertion
-- are also performed atomically through the RPC below.
DROP POLICY IF EXISTS general_stock_transfers_insert ON hospital.general_stock_transfers;
DROP POLICY IF EXISTS general_stock_transfers_update ON hospital.general_stock_transfers;
DROP POLICY IF EXISTS general_stock_transfer_items_manage ON hospital.general_stock_transfer_items;
REVOKE INSERT,UPDATE,DELETE ON hospital.general_stock_transfers,hospital.general_stock_transfer_items FROM authenticated;

CREATE OR REPLACE FUNCTION public.api_general_stock_create_transfer(
 p_organization_id uuid,p_facility_id uuid,p_transfer_number text,
 p_source_location_id uuid,p_destination_location_id uuid,p_reason text,p_lines jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,hospital,core AS $$
DECLARE t hospital.general_stock_transfers%rowtype; x jsonb; l hospital.general_stock_lots%rowtype; qty numeric; n integer:=0;
BEGIN
 IF auth.uid() IS NULL OR NOT core.has_org_permission(p_organization_id,'inventory.general.transfer.manage')
 OR NOT core.has_facility_department_access(p_organization_id,p_facility_id,NULL) THEN
  RAISE EXCEPTION 'Sem permissao para criar transferencia nesta unidade.' USING errcode='42501';
 END IF;
 IF nullif(trim(p_transfer_number),'') IS NULL OR length(trim(coalesce(p_reason,'')))<3
 OR jsonb_typeof(p_lines)<>'array' OR jsonb_array_length(p_lines)=0
 OR p_source_location_id=p_destination_location_id THEN
  RAISE EXCEPTION 'Dados da transferencia invalidos.' USING errcode='22023';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM hospital.general_stock_locations WHERE id=p_source_location_id AND organization_id=p_organization_id AND facility_id=p_facility_id AND is_active)
 OR NOT EXISTS(SELECT 1 FROM hospital.general_stock_locations WHERE id=p_destination_location_id AND organization_id=p_organization_id AND facility_id=p_facility_id AND is_active) THEN
  RAISE EXCEPTION 'Armazem de origem ou destino invalido.' USING errcode='22023';
 END IF;
 INSERT INTO hospital.general_stock_transfers(organization_id,facility_id,transfer_number,source_location_id,destination_location_id,reason,requested_by)
 VALUES(p_organization_id,p_facility_id,trim(p_transfer_number),p_source_location_id,p_destination_location_id,trim(p_reason),auth.uid())
 RETURNING * INTO t;
 FOR x IN SELECT value FROM jsonb_array_elements(p_lines) LOOP
  SELECT * INTO l FROM hospital.general_stock_lots WHERE id=(x->>'lot_id')::uuid
   AND organization_id=p_organization_id AND facility_id=p_facility_id FOR UPDATE;
  qty:=(x->>'quantity')::numeric;
  IF NOT FOUND OR l.location_id<>p_source_location_id OR l.status<>'available'
   OR qty<=0 OR l.quantity_on_hand-l.quantity_reserved-l.quantity_quarantine<qty
   OR (l.expiry_date IS NOT NULL AND l.expiry_date<current_date) THEN
   RAISE EXCEPTION 'Lote/quantidade invalido ou saldo insuficiente.' USING errcode='55000';
  END IF;
  INSERT INTO hospital.general_stock_transfer_items(organization_id,facility_id,transfer_id,source_lot_id,item_id,quantity_requested)
  VALUES(p_organization_id,p_facility_id,t.id,l.id,l.item_id,qty);
  n:=n+1;
 END LOOP;
 RETURN jsonb_build_object('transfer_id',t.id,'transfer_number',t.transfer_number,'status','draft','lines',n);
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_create_transfer(uuid,uuid,text,uuid,uuid,text,jsonb) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_create_transfer(uuid,uuid,text,uuid,uuid,text,jsonb) TO authenticated;

COMMIT;
 THEN RAISE EXCEPTION 'Chave de idempotencia invalida.' USING errcode='22023'; END IF;
 IF EXISTS(SELECT 1 FROM hospital.general_stock_movements WHERE organization_id=p_organization_id AND idempotency_key LIKE p_idempotency_key||':%') THEN
  RETURN jsonb_build_object('transfer_id',p_transfer_id,'status','already_processed');
 END IF;
 SELECT * INTO t FROM hospital.general_stock_transfers WHERE id=p_transfer_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND OR t.status<>'approved' THEN RAISE EXCEPTION 'Transferencia nao aprovada.' USING errcode='55000'; END IF;
 IF NOT core.has_facility_department_access(p_organization_id,t.facility_id,NULL) THEN RAISE EXCEPTION 'Sem acesso a unidade.' USING errcode='42501'; END IF;
 FOR i IN SELECT * FROM hospital.general_stock_transfer_items WHERE transfer_id=t.id AND organization_id=p_organization_id FOR UPDATE LOOP
  SELECT * INTO l FROM hospital.general_stock_lots WHERE id=i.source_lot_id AND organization_id=p_organization_id FOR UPDATE;
  IF l.location_id<>t.source_location_id OR l.quantity_on_hand-l.quantity_reserved-l.quantity_quarantine<i.quantity_approved THEN
   RAISE EXCEPTION 'Saldo alterado; revalide a transferencia.' USING errcode='55000';
  END IF;
  UPDATE hospital.general_stock_lots SET quantity_on_hand=quantity_on_hand-i.quantity_approved,
   status=CASE WHEN quantity_on_hand-i.quantity_approved=0 THEN 'depleted' ELSE status END,updated_at=now() WHERE id=l.id;
  INSERT INTO hospital.general_stock_movements(organization_id,facility_id,item_id,lot_id,location_id,movement_type,quantity_delta,unit_cost,source_type,source_id,source_line_id,idempotency_key,reason)
  VALUES(p_organization_id,t.facility_id,i.item_id,l.id,t.source_location_id,'transfer_out',-i.quantity_approved,l.unit_cost,'general_stock_transfer',t.id,i.id,p_idempotency_key||':'||i.id::text,'Expedicao de transferencia.');
 END LOOP;
 UPDATE hospital.general_stock_transfers SET status='dispatched',dispatched_by=auth.uid(),dispatched_at=now(),updated_at=now() WHERE id=t.id;
 RETURN jsonb_build_object('transfer_id',t.id,'status','dispatched');
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_dispatch_transfer(uuid,uuid,text) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_dispatch_transfer(uuid,uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.api_general_stock_receive_transfer(
 p_organization_id uuid,p_transfer_id uuid,p_idempotency_key text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,hospital,core AS $$
DECLARE t hospital.general_stock_transfers%rowtype; i hospital.general_stock_transfer_items%rowtype; l hospital.general_stock_lots%rowtype; new_lot uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT core.has_org_permission(p_organization_id,'inventory.general.transfer.manage') THEN
  RAISE EXCEPTION 'Sem permissao para receber transferencias.' USING errcode='42501';
 END IF;
 IF nullif(trim(p_idempotency_key),'') IS NULL THEN RAISE EXCEPTION 'Chave de idempotencia obrigatoria.' USING errcode='22023'; END IF;
 IF p_idempotency_key !~ '^[A-Za-z0-9._:-]{8,120} IF EXISTS(SELECT 1 FROM hospital.general_stock_movements WHERE organization_id=p_organization_id AND idempotency_key LIKE p_idempotency_key||':%') THEN
  RETURN jsonb_build_object('transfer_id',p_transfer_id,'status','already_processed');
 END IF;
 SELECT * INTO t FROM hospital.general_stock_transfers WHERE id=p_transfer_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND OR t.status<>'dispatched' THEN RAISE EXCEPTION 'Transferencia nao expedida ou ja recebida.' USING errcode='55000'; END IF;
 IF NOT core.has_facility_department_access(p_organization_id,t.facility_id,NULL) THEN RAISE EXCEPTION 'Sem acesso a unidade.' USING errcode='42501'; END IF;
 FOR i IN SELECT * FROM hospital.general_stock_transfer_items WHERE transfer_id=t.id AND organization_id=p_organization_id FOR UPDATE LOOP
  SELECT * INTO l FROM hospital.general_stock_lots WHERE id=i.source_lot_id AND organization_id=p_organization_id;
  INSERT INTO hospital.general_stock_lots(organization_id,facility_id,item_id,location_id,lot_number,expiry_date,quantity_on_hand,unit_cost,currency_code,status)
  VALUES(p_organization_id,t.facility_id,i.item_id,t.destination_location_id,l.lot_number,l.expiry_date,i.quantity_approved,i.unit_cost,l.currency_code,'available')
  RETURNING id INTO new_lot;
  UPDATE hospital.general_stock_transfer_items SET quantity_received=quantity_approved WHERE id=i.id;
  INSERT INTO hospital.general_stock_movements(organization_id,facility_id,item_id,lot_id,location_id,movement_type,quantity_delta,unit_cost,source_type,source_id,source_line_id,idempotency_key,reason)
  VALUES(p_organization_id,t.facility_id,i.item_id,new_lot,t.destination_location_id,'transfer_in',i.quantity_approved,i.unit_cost,'general_stock_transfer',t.id,i.id,p_idempotency_key||':'||i.id::text,'Recepcao de transferencia.');
 END LOOP;
 UPDATE hospital.general_stock_transfers SET status='received',received_by=auth.uid(),received_at=now(),updated_at=now() WHERE id=t.id;
 RETURN jsonb_build_object('transfer_id',t.id,'status','received');
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_receive_transfer(uuid,uuid,text) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_receive_transfer(uuid,uuid,text) TO authenticated;


-- Lock transfer rows to RPC-only state transitions. Draft creation and line insertion
-- are also performed atomically through the RPC below.
DROP POLICY IF EXISTS general_stock_transfers_insert ON hospital.general_stock_transfers;
DROP POLICY IF EXISTS general_stock_transfers_update ON hospital.general_stock_transfers;
DROP POLICY IF EXISTS general_stock_transfer_items_manage ON hospital.general_stock_transfer_items;
REVOKE INSERT,UPDATE,DELETE ON hospital.general_stock_transfers,hospital.general_stock_transfer_items FROM authenticated;

CREATE OR REPLACE FUNCTION public.api_general_stock_create_transfer(
 p_organization_id uuid,p_facility_id uuid,p_transfer_number text,
 p_source_location_id uuid,p_destination_location_id uuid,p_reason text,p_lines jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,hospital,core AS $$
DECLARE t hospital.general_stock_transfers%rowtype; x jsonb; l hospital.general_stock_lots%rowtype; qty numeric; n integer:=0;
BEGIN
 IF auth.uid() IS NULL OR NOT core.has_org_permission(p_organization_id,'inventory.general.transfer.manage')
 OR NOT core.has_facility_department_access(p_organization_id,p_facility_id,NULL) THEN
  RAISE EXCEPTION 'Sem permissao para criar transferencia nesta unidade.' USING errcode='42501';
 END IF;
 IF nullif(trim(p_transfer_number),'') IS NULL OR length(trim(coalesce(p_reason,'')))<3
 OR jsonb_typeof(p_lines)<>'array' OR jsonb_array_length(p_lines)=0
 OR p_source_location_id=p_destination_location_id THEN
  RAISE EXCEPTION 'Dados da transferencia invalidos.' USING errcode='22023';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM hospital.general_stock_locations WHERE id=p_source_location_id AND organization_id=p_organization_id AND facility_id=p_facility_id AND is_active)
 OR NOT EXISTS(SELECT 1 FROM hospital.general_stock_locations WHERE id=p_destination_location_id AND organization_id=p_organization_id AND facility_id=p_facility_id AND is_active) THEN
  RAISE EXCEPTION 'Armazem de origem ou destino invalido.' USING errcode='22023';
 END IF;
 INSERT INTO hospital.general_stock_transfers(organization_id,facility_id,transfer_number,source_location_id,destination_location_id,reason,requested_by)
 VALUES(p_organization_id,p_facility_id,trim(p_transfer_number),p_source_location_id,p_destination_location_id,trim(p_reason),auth.uid())
 RETURNING * INTO t;
 FOR x IN SELECT value FROM jsonb_array_elements(p_lines) LOOP
  SELECT * INTO l FROM hospital.general_stock_lots WHERE id=(x->>'lot_id')::uuid
   AND organization_id=p_organization_id AND facility_id=p_facility_id FOR UPDATE;
  qty:=(x->>'quantity')::numeric;
  IF NOT FOUND OR l.location_id<>p_source_location_id OR l.status<>'available'
   OR qty<=0 OR l.quantity_on_hand-l.quantity_reserved-l.quantity_quarantine<qty
   OR (l.expiry_date IS NOT NULL AND l.expiry_date<current_date) THEN
   RAISE EXCEPTION 'Lote/quantidade invalido ou saldo insuficiente.' USING errcode='55000';
  END IF;
  INSERT INTO hospital.general_stock_transfer_items(organization_id,facility_id,transfer_id,source_lot_id,item_id,quantity_requested)
  VALUES(p_organization_id,p_facility_id,t.id,l.id,l.item_id,qty);
  n:=n+1;
 END LOOP;
 RETURN jsonb_build_object('transfer_id',t.id,'transfer_number',t.transfer_number,'status','draft','lines',n);
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_create_transfer(uuid,uuid,text,uuid,uuid,text,jsonb) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_create_transfer(uuid,uuid,text,uuid,uuid,text,jsonb) TO authenticated;

COMMIT;
 THEN RAISE EXCEPTION 'Chave de idempotencia invalida.' USING errcode='22023'; END IF;
 IF EXISTS(SELECT 1 FROM hospital.general_stock_movements WHERE organization_id=p_organization_id AND idempotency_key LIKE p_idempotency_key||':%') THEN
  RETURN jsonb_build_object('transfer_id',p_transfer_id,'status','already_processed');
 END IF;
 SELECT * INTO t FROM hospital.general_stock_transfers WHERE id=p_transfer_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND OR t.status<>'dispatched' THEN RAISE EXCEPTION 'Transferencia nao expedida ou ja recebida.' USING errcode='55000'; END IF;
 IF NOT core.has_facility_department_access(p_organization_id,t.facility_id,NULL) THEN RAISE EXCEPTION 'Sem acesso a unidade.' USING errcode='42501'; END IF;
 FOR i IN SELECT * FROM hospital.general_stock_transfer_items WHERE transfer_id=t.id AND organization_id=p_organization_id FOR UPDATE LOOP
  SELECT * INTO l FROM hospital.general_stock_lots WHERE id=i.source_lot_id AND organization_id=p_organization_id;
  INSERT INTO hospital.general_stock_lots(organization_id,facility_id,item_id,location_id,lot_number,expiry_date,quantity_on_hand,unit_cost,currency_code,status)
  VALUES(p_organization_id,t.facility_id,i.item_id,t.destination_location_id,l.lot_number,l.expiry_date,i.quantity_approved,i.unit_cost,l.currency_code,'available')
  RETURNING id INTO new_lot;
  UPDATE hospital.general_stock_transfer_items SET quantity_received=quantity_approved WHERE id=i.id;
  INSERT INTO hospital.general_stock_movements(organization_id,facility_id,item_id,lot_id,location_id,movement_type,quantity_delta,unit_cost,source_type,source_id,source_line_id,idempotency_key,reason)
  VALUES(p_organization_id,t.facility_id,i.item_id,new_lot,t.destination_location_id,'transfer_in',i.quantity_approved,i.unit_cost,'general_stock_transfer',t.id,i.id,p_idempotency_key||':'||i.id::text,'Recepcao de transferencia.');
 END LOOP;
 UPDATE hospital.general_stock_transfers SET status='received',received_by=auth.uid(),received_at=now(),updated_at=now() WHERE id=t.id;
 RETURN jsonb_build_object('transfer_id',t.id,'status','received');
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_receive_transfer(uuid,uuid,text) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_receive_transfer(uuid,uuid,text) TO authenticated;


-- Lock transfer rows to RPC-only state transitions. Draft creation and line insertion
-- are also performed atomically through the RPC below.
DROP POLICY IF EXISTS general_stock_transfers_insert ON hospital.general_stock_transfers;
DROP POLICY IF EXISTS general_stock_transfers_update ON hospital.general_stock_transfers;
DROP POLICY IF EXISTS general_stock_transfer_items_manage ON hospital.general_stock_transfer_items;
REVOKE INSERT,UPDATE,DELETE ON hospital.general_stock_transfers,hospital.general_stock_transfer_items FROM authenticated;

CREATE OR REPLACE FUNCTION public.api_general_stock_create_transfer(
 p_organization_id uuid,p_facility_id uuid,p_transfer_number text,
 p_source_location_id uuid,p_destination_location_id uuid,p_reason text,p_lines jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,hospital,core AS $$
DECLARE t hospital.general_stock_transfers%rowtype; x jsonb; l hospital.general_stock_lots%rowtype; qty numeric; n integer:=0;
BEGIN
 IF auth.uid() IS NULL OR NOT core.has_org_permission(p_organization_id,'inventory.general.transfer.manage')
 OR NOT core.has_facility_department_access(p_organization_id,p_facility_id,NULL) THEN
  RAISE EXCEPTION 'Sem permissao para criar transferencia nesta unidade.' USING errcode='42501';
 END IF;
 IF nullif(trim(p_transfer_number),'') IS NULL OR length(trim(coalesce(p_reason,'')))<3
 OR jsonb_typeof(p_lines)<>'array' OR jsonb_array_length(p_lines)=0
 OR p_source_location_id=p_destination_location_id THEN
  RAISE EXCEPTION 'Dados da transferencia invalidos.' USING errcode='22023';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM hospital.general_stock_locations WHERE id=p_source_location_id AND organization_id=p_organization_id AND facility_id=p_facility_id AND is_active)
 OR NOT EXISTS(SELECT 1 FROM hospital.general_stock_locations WHERE id=p_destination_location_id AND organization_id=p_organization_id AND facility_id=p_facility_id AND is_active) THEN
  RAISE EXCEPTION 'Armazem de origem ou destino invalido.' USING errcode='22023';
 END IF;
 INSERT INTO hospital.general_stock_transfers(organization_id,facility_id,transfer_number,source_location_id,destination_location_id,reason,requested_by)
 VALUES(p_organization_id,p_facility_id,trim(p_transfer_number),p_source_location_id,p_destination_location_id,trim(p_reason),auth.uid())
 RETURNING * INTO t;
 FOR x IN SELECT value FROM jsonb_array_elements(p_lines) LOOP
  SELECT * INTO l FROM hospital.general_stock_lots WHERE id=(x->>'lot_id')::uuid
   AND organization_id=p_organization_id AND facility_id=p_facility_id FOR UPDATE;
  qty:=(x->>'quantity')::numeric;
  IF NOT FOUND OR l.location_id<>p_source_location_id OR l.status<>'available'
   OR qty<=0 OR l.quantity_on_hand-l.quantity_reserved-l.quantity_quarantine<qty
   OR (l.expiry_date IS NOT NULL AND l.expiry_date<current_date) THEN
   RAISE EXCEPTION 'Lote/quantidade invalido ou saldo insuficiente.' USING errcode='55000';
  END IF;
  INSERT INTO hospital.general_stock_transfer_items(organization_id,facility_id,transfer_id,source_lot_id,item_id,quantity_requested)
  VALUES(p_organization_id,p_facility_id,t.id,l.id,l.item_id,qty);
  n:=n+1;
 END LOOP;
 RETURN jsonb_build_object('transfer_id',t.id,'transfer_number',t.transfer_number,'status','draft','lines',n);
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_create_transfer(uuid,uuid,text,uuid,uuid,text,jsonb) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_create_transfer(uuid,uuid,text,uuid,uuid,text,jsonb) TO authenticated;

COMMIT;
