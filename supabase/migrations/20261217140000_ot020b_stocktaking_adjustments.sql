BEGIN;

INSERT INTO core.permissions(permission_code,domain,description)
VALUES
 ('inventory.general.count.manage','inventory','Criar e registar contagens fisicas do Armazem Geral.'),
 ('inventory.general.count.approve','inventory','Rever e aprovar contagens fisicas e ajustes do Armazem Geral.'),
 ('inventory.general.quarantine.manage','inventory','Colocar e libertar stock em quarentena.'),
 ('inventory.general.return.manage','inventory','Registar devolucoes de materiais ao Armazem Geral.')
ON CONFLICT (permission_code) DO NOTHING;

INSERT INTO core.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM core.roles r
JOIN core.permissions p ON p.permission_code IN (
 'inventory.general.count.manage','inventory.general.count.approve',
 'inventory.general.quarantine.manage','inventory.general.return.manage'
)
WHERE r.role_key IN ('warehouse_manager','group_owner','institution_admin','hospital_admin')
ON CONFLICT(role_id,permission_id) DO NOTHING;

CREATE TABLE IF NOT EXISTS hospital.general_stock_counts (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL,
 facility_id uuid NOT NULL,
 location_id uuid NOT NULL,
 count_number text NOT NULL,
 status text NOT NULL DEFAULT 'draft' CHECK(status IN ('draft','submitted','approved','rejected','posted','cancelled')),
 notes text,
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 submitted_by uuid REFERENCES auth.users(id),
 submitted_at timestamptz,
 reviewed_by uuid REFERENCES auth.users(id),
 reviewed_at timestamptz,
 review_notes text,
 posted_by uuid REFERENCES auth.users(id),
 posted_at timestamptz,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 CONSTRAINT general_stock_counts_org_number_uk UNIQUE(organization_id,count_number),
 CONSTRAINT general_stock_counts_id_org_facility_uk UNIQUE(id,organization_id,facility_id),
 CONSTRAINT general_stock_counts_location_fk FOREIGN KEY(location_id,organization_id,facility_id)
  REFERENCES hospital.general_stock_locations(id,organization_id,facility_id) ON DELETE RESTRICT
);

CREATE TABLE IF NOT EXISTS hospital.general_stock_count_items (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL,
 facility_id uuid NOT NULL,
 count_id uuid NOT NULL,
 lot_id uuid NOT NULL,
 item_id uuid NOT NULL,
 expected_quantity numeric(18,3) NOT NULL CHECK(expected_quantity>=0),
 counted_quantity numeric(18,3) CHECK(counted_quantity>=0),
 variance_quantity numeric(18,3) GENERATED ALWAYS AS (counted_quantity-expected_quantity) STORED,
 notes text,
 counted_by uuid REFERENCES auth.users(id),
 counted_at timestamptz,
 created_at timestamptz NOT NULL DEFAULT now(),
 CONSTRAINT general_stock_count_items_count_fk FOREIGN KEY(count_id,organization_id,facility_id)
  REFERENCES hospital.general_stock_counts(id,organization_id,facility_id) ON DELETE RESTRICT,
 CONSTRAINT general_stock_count_items_lot_fk FOREIGN KEY(lot_id,organization_id,facility_id)
  REFERENCES hospital.general_stock_lots(id,organization_id,facility_id) ON DELETE RESTRICT,
 CONSTRAINT general_stock_count_items_item_fk FOREIGN KEY(item_id,organization_id)
  REFERENCES hospital.general_stock_items(id,organization_id) ON DELETE RESTRICT,
 CONSTRAINT general_stock_count_items_count_lot_uk UNIQUE(count_id,lot_id)
);

CREATE INDEX IF NOT EXISTS general_stock_counts_org_status_idx
 ON hospital.general_stock_counts(organization_id,status,created_at DESC);
CREATE INDEX IF NOT EXISTS general_stock_count_items_count_idx
 ON hospital.general_stock_count_items(organization_id,count_id);

ALTER TABLE hospital.general_stock_counts ENABLE ROW LEVEL SECURITY;
ALTER TABLE hospital.general_stock_counts FORCE ROW LEVEL SECURITY;
ALTER TABLE hospital.general_stock_count_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE hospital.general_stock_count_items FORCE ROW LEVEL SECURITY;

CREATE POLICY general_stock_counts_read ON hospital.general_stock_counts FOR SELECT TO authenticated
 USING(core.has_org_permission(organization_id,'inventory.general.read')
  OR core.has_org_permission(organization_id,'inventory.general.count.manage')
  OR core.has_org_permission(organization_id,'inventory.general.count.approve'));
CREATE POLICY general_stock_count_items_read ON hospital.general_stock_count_items FOR SELECT TO authenticated
 USING(core.has_org_permission(organization_id,'inventory.general.read')
  OR core.has_org_permission(organization_id,'inventory.general.count.manage')
  OR core.has_org_permission(organization_id,'inventory.general.count.approve'));

REVOKE ALL ON TABLE hospital.general_stock_counts,hospital.general_stock_count_items FROM anon;
REVOKE INSERT,UPDATE,DELETE ON TABLE hospital.general_stock_counts,hospital.general_stock_count_items FROM authenticated;
GRANT SELECT ON TABLE hospital.general_stock_counts,hospital.general_stock_count_items TO authenticated;

CREATE OR REPLACE FUNCTION public.api_general_stock_create_count(
 p_organization_id uuid,p_facility_id uuid,p_location_id uuid,p_count_number text,p_notes text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,hospital,core AS $$
DECLARE v_location hospital.general_stock_locations%rowtype; v_count hospital.general_stock_counts%rowtype; v_lines integer;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTHENTICATION_REQUIRED' USING errcode='28000'; END IF;
 IF NOT core.password_rotation_access_allowed() THEN RAISE EXCEPTION 'PASSWORD_UPDATE_REQUIRED' USING errcode='42501'; END IF;
 IF auth.uid() IS NULL OR NOT core.has_org_permission(p_organization_id,'inventory.general.count.manage') THEN
  RAISE EXCEPTION 'Sem permissao para iniciar inventario.' USING errcode='42501';
 END IF;
 IF nullif(trim(p_count_number),'') IS NULL THEN RAISE EXCEPTION 'Numero de inventario obrigatorio.' USING errcode='22023'; END IF;
 SELECT * INTO v_location FROM hospital.general_stock_locations
 WHERE id=p_location_id AND organization_id=p_organization_id AND facility_id=p_facility_id AND is_active FOR UPDATE;
 IF NOT FOUND OR NOT core.has_facility_department_access(p_organization_id,p_facility_id,v_location.department_id) THEN
  RAISE EXCEPTION 'Armazem inexistente ou fora do ambito de acesso.' USING errcode='42501';
 END IF;
 INSERT INTO hospital.general_stock_counts(organization_id,facility_id,location_id,count_number,notes)
 VALUES(p_organization_id,p_facility_id,p_location_id,trim(p_count_number),nullif(trim(p_notes),''))
 RETURNING * INTO v_count;
 INSERT INTO hospital.general_stock_count_items(organization_id,facility_id,count_id,lot_id,item_id,expected_quantity)
 SELECT p_organization_id,p_facility_id,v_count.id,l.id,l.item_id,l.quantity_on_hand
 FROM hospital.general_stock_lots l
 WHERE l.organization_id=p_organization_id AND l.facility_id=p_facility_id AND l.location_id=p_location_id
 ORDER BY l.item_id,l.expiry_date NULLS LAST,l.created_at,l.id;
 GET DIAGNOSTICS v_lines=ROW_COUNT;
 IF v_lines=0 THEN RAISE EXCEPTION 'Este armazem nao tem lotes registados para inventariar. Artigos sem lote devem ser regularizados antes da contagem.' USING errcode='55000'; END IF;
 RETURN jsonb_build_object('count_id',v_count.id,'count_number',v_count.count_number,'lines_created',v_lines,'status',v_count.status);
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_create_count(uuid,uuid,uuid,text,text) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_create_count(uuid,uuid,uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.api_general_stock_record_count_line(
 p_organization_id uuid,p_count_item_id uuid,p_counted_quantity numeric,p_notes text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,hospital,core AS $$
DECLARE v_line hospital.general_stock_count_items%rowtype; v_count hospital.general_stock_counts%rowtype;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTHENTICATION_REQUIRED' USING errcode='28000'; END IF;
 IF NOT core.password_rotation_access_allowed() THEN RAISE EXCEPTION 'PASSWORD_UPDATE_REQUIRED' USING errcode='42501'; END IF;
 IF auth.uid() IS NULL OR NOT core.has_org_permission(p_organization_id,'inventory.general.count.manage') THEN
  RAISE EXCEPTION 'Sem permissao para registar contagem.' USING errcode='42501';
 END IF;
 IF p_counted_quantity IS NULL OR p_counted_quantity<0 THEN RAISE EXCEPTION 'Quantidade contada invalida.' USING errcode='22023'; END IF;
 SELECT * INTO v_line FROM hospital.general_stock_count_items
 WHERE id=p_count_item_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Linha de inventario nao encontrada.' USING errcode='P0002'; END IF;
 SELECT * INTO v_count FROM hospital.general_stock_counts
 WHERE id=v_line.count_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND OR v_count.status<>'draft'
 OR NOT core.has_facility_department_access(p_organization_id,v_count.facility_id,
  (SELECT department_id FROM hospital.general_stock_locations WHERE id=v_count.location_id AND organization_id=p_organization_id)) THEN
  RAISE EXCEPTION 'Inventario nao esta em rascunho ou fora do ambito de acesso.' USING errcode='42501';
 END IF;
 UPDATE hospital.general_stock_count_items SET counted_quantity=p_counted_quantity,
 notes=nullif(trim(p_notes),''),counted_by=auth.uid(),counted_at=now() WHERE id=v_line.id;
 RETURN jsonb_build_object('count_item_id',v_line.id,'variance',p_counted_quantity-v_line.expected_quantity);
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_record_count_line(uuid,uuid,numeric,text) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_record_count_line(uuid,uuid,numeric,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.api_general_stock_submit_count(
 p_organization_id uuid,p_count_id uuid
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,hospital,core AS $$
DECLARE v_count hospital.general_stock_counts%rowtype;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTHENTICATION_REQUIRED' USING errcode='28000'; END IF;
 IF NOT core.password_rotation_access_allowed() THEN RAISE EXCEPTION 'PASSWORD_UPDATE_REQUIRED' USING errcode='42501'; END IF;
 IF auth.uid() IS NULL OR NOT core.has_org_permission(p_organization_id,'inventory.general.count.manage') THEN RAISE EXCEPTION 'Sem permissao para submeter inventario.' USING errcode='42501'; END IF;
 SELECT * INTO v_count FROM hospital.general_stock_counts WHERE id=p_count_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND OR v_count.status<>'draft' THEN RAISE EXCEPTION 'Inventario nao esta em rascunho.' USING errcode='55000'; END IF;
 IF NOT core.has_facility_department_access(p_organization_id,v_count.facility_id,
  (SELECT department_id FROM hospital.general_stock_locations WHERE id=v_count.location_id AND organization_id=p_organization_id)) THEN
  RAISE EXCEPTION 'Inventario fora do ambito de acesso.' USING errcode='42501';
 END IF;
 IF EXISTS(SELECT 1 FROM hospital.general_stock_count_items WHERE count_id=p_count_id AND organization_id=p_organization_id AND counted_quantity IS NULL) THEN
  RAISE EXCEPTION 'Todas as linhas devem ser contadas antes da submissao.' USING errcode='22023';
 END IF;
 UPDATE hospital.general_stock_counts SET status='submitted',submitted_by=auth.uid(),submitted_at=now(),updated_at=now() WHERE id=p_count_id;
 RETURN jsonb_build_object('count_id',p_count_id,'status','submitted');
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_submit_count(uuid,uuid) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_submit_count(uuid,uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.api_general_stock_review_count(
 p_organization_id uuid,p_count_id uuid,p_decision text,p_review_notes text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,hospital,core AS $$
DECLARE v_count hospital.general_stock_counts%rowtype;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTHENTICATION_REQUIRED' USING errcode='28000'; END IF;
 IF NOT core.password_rotation_access_allowed() THEN RAISE EXCEPTION 'PASSWORD_UPDATE_REQUIRED' USING errcode='42501'; END IF;
 IF auth.uid() IS NULL OR NOT core.has_org_permission(p_organization_id,'inventory.general.count.approve') THEN RAISE EXCEPTION 'Sem permissao para aprovar inventario.' USING errcode='42501'; END IF;
 IF p_decision NOT IN ('approve','reject') THEN RAISE EXCEPTION 'Decisao invalida.' USING errcode='22023'; END IF;
 SELECT * INTO v_count FROM hospital.general_stock_counts WHERE id=p_count_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND OR v_count.status<>'submitted' THEN RAISE EXCEPTION 'Inventario nao esta submetido.' USING errcode='55000'; END IF;
 IF NOT core.has_facility_department_access(p_organization_id,v_count.facility_id,(SELECT department_id FROM hospital.general_stock_locations WHERE id=v_count.location_id AND organization_id=p_organization_id)) THEN RAISE EXCEPTION 'Inventario fora do ambito de acesso.' USING errcode='42501'; END IF;
 IF v_count.created_by=auth.uid() THEN RAISE EXCEPTION 'O autor do inventario nao pode aprovar o proprio inventario.' USING errcode='42501'; END IF;
 UPDATE hospital.general_stock_counts SET status=CASE WHEN p_decision='approve' THEN 'approved' ELSE 'rejected' END,
 reviewed_by=auth.uid(),reviewed_at=now(),review_notes=nullif(trim(p_review_notes),''),updated_at=now()
 WHERE id=p_count_id;
 RETURN jsonb_build_object('count_id',p_count_id,'status',CASE WHEN p_decision='approve' THEN 'approved' ELSE 'rejected' END);
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_review_count(uuid,uuid,text,text) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_review_count(uuid,uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.api_general_stock_post_count(
 p_organization_id uuid,p_count_id uuid
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,hospital,core AS $$
DECLARE v_count hospital.general_stock_counts%rowtype; v_line hospital.general_stock_count_items%rowtype;
 v_lot hospital.general_stock_lots%rowtype; v_delta numeric; v_posted integer:=0;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTHENTICATION_REQUIRED' USING errcode='28000'; END IF;
 IF NOT core.password_rotation_access_allowed() THEN RAISE EXCEPTION 'PASSWORD_UPDATE_REQUIRED' USING errcode='42501'; END IF;
 IF auth.uid() IS NULL OR NOT core.has_org_permission(p_organization_id,'inventory.general.count.approve') THEN RAISE EXCEPTION 'Sem permissao para aplicar ajustes.' USING errcode='42501'; END IF;
 SELECT * INTO v_count FROM hospital.general_stock_counts WHERE id=p_count_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND OR v_count.status<>'approved' THEN RAISE EXCEPTION 'Inventario tem de estar aprovado antes de aplicar ajustes.' USING errcode='55000'; END IF;
 IF NOT core.has_facility_department_access(p_organization_id,v_count.facility_id,(SELECT department_id FROM hospital.general_stock_locations WHERE id=v_count.location_id AND organization_id=p_organization_id)) THEN RAISE EXCEPTION 'Inventario fora do ambito de acesso.' USING errcode='42501'; END IF;
 IF v_count.reviewed_by=auth.uid() THEN RAISE EXCEPTION 'O revisor nao pode aplicar o proprio inventario.' USING errcode='42501'; END IF;
 FOR v_line IN SELECT * FROM hospital.general_stock_count_items WHERE count_id=p_count_id AND organization_id=p_organization_id ORDER BY lot_id FOR UPDATE LOOP
  SELECT * INTO v_lot FROM hospital.general_stock_lots WHERE id=v_line.lot_id AND organization_id=p_organization_id FOR UPDATE;
  IF NOT FOUND OR v_lot.location_id<>v_count.location_id OR v_lot.facility_id<>v_count.facility_id THEN
   RAISE EXCEPTION 'O lote mudou de armazem desde a abertura do inventario; reabra a contagem.' USING errcode='55000';
  END IF;
  IF v_lot.quantity_on_hand<>v_line.expected_quantity THEN
   RAISE EXCEPTION 'O saldo do lote foi movimentado durante o inventario; cancele e refaca a contagem para evitar sobrescrever movimentos.' USING errcode='55000';
  END IF;
  v_delta:=v_line.counted_quantity-v_lot.quantity_on_hand;
  IF v_line.counted_quantity<v_lot.quantity_reserved+v_lot.quantity_quarantine THEN
   RAISE EXCEPTION 'A contagem nao pode ficar abaixo das quantidades reservadas ou em quarentena.' USING errcode='55000';
  END IF;
  IF v_delta<>0 THEN
   UPDATE hospital.general_stock_lots SET quantity_on_hand=v_line.counted_quantity,
    status=CASE WHEN v_line.counted_quantity=0 THEN 'depleted' WHEN status='depleted' THEN 'available' ELSE status END,updated_at=now()
   WHERE id=v_lot.id;
   INSERT INTO hospital.general_stock_movements(organization_id,facility_id,item_id,lot_id,location_id,movement_type,quantity_delta,unit_cost,source_type,source_id,source_line_id,idempotency_key,reason)
   VALUES(p_organization_id,v_count.facility_id,v_lot.item_id,v_lot.id,v_lot.location_id,
    CASE WHEN v_delta>0 THEN 'adjustment_in' ELSE 'adjustment_out' END,v_delta,v_lot.unit_cost,
    'stock_count',v_count.id,v_line.id,'count:'||v_line.id::text,'Ajuste aprovado por inventario fisico.');
   v_posted:=v_posted+1;
  END IF;
 END LOOP;
 UPDATE hospital.general_stock_counts SET status='posted',posted_by=auth.uid(),posted_at=now(),updated_at=now() WHERE id=p_count_id;
 RETURN jsonb_build_object('count_id',p_count_id,'status','posted','adjusted_lines',v_posted);
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_post_count(uuid,uuid) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_post_count(uuid,uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.api_general_stock_quarantine(
 p_organization_id uuid,p_lot_id uuid,p_quantity numeric,p_reason text,p_release boolean,p_idempotency_key text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,hospital,core AS $$
DECLARE v_lot hospital.general_stock_lots%rowtype; v_type text; v_move hospital.general_stock_movements%rowtype;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTHENTICATION_REQUIRED' USING errcode='28000'; END IF;
 IF NOT core.password_rotation_access_allowed() THEN RAISE EXCEPTION 'PASSWORD_UPDATE_REQUIRED' USING errcode='42501'; END IF;
 IF auth.uid() IS NULL OR NOT core.has_org_permission(p_organization_id,'inventory.general.quarantine.manage') THEN
  RAISE EXCEPTION 'Sem permissao para gerir quarentena.' USING errcode='42501';
 END IF;
 IF p_quantity IS NULL OR p_quantity<=0 OR length(trim(coalesce(p_reason,'')))<3
 OR nullif(trim(coalesce(p_idempotency_key,'')),'') IS NULL
 OR p_idempotency_key !~ '^[A-Za-z0-9._:-]{8,120}
  RAISE EXCEPTION 'Quantidade, motivo e chave de operacao obrigatorios.' USING errcode='22023';
 END IF;
 SELECT * INTO v_move FROM hospital.general_stock_movements WHERE organization_id=p_organization_id AND idempotency_key=p_idempotency_key;
 IF FOUND THEN
  IF NOT core.has_facility_department_access(p_organization_id,v_move.facility_id,
   (SELECT department_id FROM hospital.general_stock_locations WHERE id=v_move.location_id AND organization_id=p_organization_id)) THEN
   RAISE EXCEPTION 'Operacao fora do ambito de acesso.' USING errcode='42501';
  END IF;
  IF v_move.lot_id<>p_lot_id
  OR v_move.movement_type<>CASE WHEN p_release THEN 'release_quarantine' ELSE 'quarantine' END
  OR abs(v_move.quantity_delta)<>p_quantity
  OR v_move.reason IS DISTINCT FROM trim(p_reason) THEN
   RAISE EXCEPTION 'A chave de idempotencia ja foi usada com parametros diferentes.' USING errcode='22023';
  END IF;
  RETURN jsonb_build_object('movement_id',v_move.id,'status','already_processed');
 END IF;
 SELECT * INTO v_lot FROM hospital.general_stock_lots WHERE id=p_lot_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND OR NOT core.has_facility_department_access(p_organization_id,v_lot.facility_id,
  (SELECT department_id FROM hospital.general_stock_locations WHERE id=v_lot.location_id AND organization_id=p_organization_id)) THEN
  RAISE EXCEPTION 'Lote inexistente ou fora do ambito de acesso.' USING errcode='42501';
 END IF;
 IF p_release THEN
  IF v_lot.quantity_quarantine<p_quantity THEN RAISE EXCEPTION 'Quantidade superior ao saldo em quarentena.' USING errcode='55000'; END IF;
  UPDATE hospital.general_stock_lots SET quantity_quarantine=quantity_quarantine-p_quantity,
   status=CASE WHEN status='quarantine' AND quantity_quarantine-p_quantity=0 THEN 'available' ELSE status END,
   updated_at=now() WHERE id=v_lot.id;
  v_type:='release_quarantine';
 ELSE
  IF v_lot.status NOT IN ('available','quarantine')
  OR v_lot.quantity_on_hand-v_lot.quantity_reserved-v_lot.quantity_quarantine<p_quantity THEN
   RAISE EXCEPTION 'Quantidade indisponivel para quarentena.' USING errcode='55000';
  END IF;
  UPDATE hospital.general_stock_lots SET quantity_quarantine=quantity_quarantine+p_quantity,
   status=CASE WHEN quantity_quarantine+p_quantity=quantity_on_hand THEN 'quarantine' ELSE status END,
   updated_at=now() WHERE id=v_lot.id;
  v_type:='quarantine';
 END IF;
 INSERT INTO hospital.general_stock_movements(organization_id,facility_id,item_id,lot_id,location_id,movement_type,quantity_delta,unit_cost,source_type,source_id,idempotency_key,reason)
 VALUES(p_organization_id,v_lot.facility_id,v_lot.item_id,v_lot.id,v_lot.location_id,v_type,
  CASE WHEN p_release THEN p_quantity ELSE -p_quantity END,v_lot.unit_cost,'quarantine',v_lot.id,p_idempotency_key,trim(p_reason))
 RETURNING * INTO v_move;
 RETURN jsonb_build_object('movement_id',v_move.id,'movement_type',v_type,'quantity',p_quantity);
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_quarantine(uuid,uuid,numeric,text,boolean,text) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_quarantine(uuid,uuid,numeric,text,boolean,text) TO authenticated;


CREATE OR REPLACE FUNCTION public.api_general_stock_return(
 p_organization_id uuid,p_lot_id uuid,p_source_movement_id uuid,p_quantity numeric,p_reason text,p_idempotency_key text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,hospital,core AS $$
DECLARE v_lot hospital.general_stock_lots%rowtype; v_issue hospital.general_stock_movements%rowtype;
 v_move hospital.general_stock_movements%rowtype; v_already_returned numeric;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTHENTICATION_REQUIRED' USING errcode='28000'; END IF;
 IF NOT core.password_rotation_access_allowed() THEN RAISE EXCEPTION 'PASSWORD_UPDATE_REQUIRED' USING errcode='42501'; END IF;
 IF auth.uid() IS NULL OR NOT core.has_org_permission(p_organization_id,'inventory.general.return.manage') THEN
  RAISE EXCEPTION 'Sem permissao para devolucoes.' USING errcode='42501';
 END IF;
 IF p_quantity IS NULL OR p_quantity<=0 OR p_source_movement_id IS NULL OR length(trim(coalesce(p_reason,'')))<3
 OR nullif(trim(coalesce(p_idempotency_key,'')),'') IS NULL
 OR p_idempotency_key !~ '^[A-Za-z0-9._:-]{8,120}
  RAISE EXCEPTION 'Quantidade, movimento de origem, motivo e chave de operacao obrigatorios.' USING errcode='22023';
 END IF;
 SELECT * INTO v_move FROM hospital.general_stock_movements WHERE organization_id=p_organization_id AND idempotency_key=p_idempotency_key;
 IF FOUND THEN
  IF NOT core.has_facility_department_access(p_organization_id,v_move.facility_id,
   (SELECT department_id FROM hospital.general_stock_locations WHERE id=v_move.location_id AND organization_id=p_organization_id)) THEN
   RAISE EXCEPTION 'Operacao fora do ambito de acesso.' USING errcode='42501';
  END IF;
  IF v_move.movement_type<>'return' OR v_move.lot_id<>p_lot_id
  OR v_move.source_id<>p_source_movement_id OR v_move.quantity_delta<>p_quantity
  OR v_move.reason IS DISTINCT FROM trim(p_reason) THEN
   RAISE EXCEPTION 'A chave de idempotencia ja foi usada com parametros diferentes.' USING errcode='22023';
  END IF;
  RETURN jsonb_build_object('movement_id',v_move.id,'status','already_processed');
 END IF;
 SELECT * INTO v_lot FROM hospital.general_stock_lots WHERE id=p_lot_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND OR NOT core.has_facility_department_access(p_organization_id,v_lot.facility_id,
  (SELECT department_id FROM hospital.general_stock_locations WHERE id=v_lot.location_id AND organization_id=p_organization_id)) THEN
  RAISE EXCEPTION 'Lote inexistente ou fora do ambito de acesso.' USING errcode='42501';
 END IF;
 IF v_lot.expiry_date IS NOT NULL AND v_lot.expiry_date<current_date THEN
  RAISE EXCEPTION 'Nao e permitido devolver para stock disponivel um lote expirado.' USING errcode='55000';
 END IF;
 SELECT * INTO v_issue FROM hospital.general_stock_movements
 WHERE id=p_source_movement_id AND organization_id=p_organization_id AND lot_id=p_lot_id
 AND movement_type='issue' AND quantity_delta<0 FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Movimento de saida original nao encontrado.' USING errcode='P0002'; END IF;
 SELECT coalesce(sum(quantity_delta),0) INTO v_already_returned FROM hospital.general_stock_movements
 WHERE organization_id=p_organization_id AND movement_type='return' AND source_type='issue_return' AND source_id=v_issue.id;
 IF p_quantity>abs(v_issue.quantity_delta)-v_already_returned THEN
  RAISE EXCEPTION 'A quantidade devolvida excede a quantidade ainda nao devolvida da saida original.' USING errcode='55000';
 END IF;
 UPDATE hospital.general_stock_lots SET quantity_on_hand=quantity_on_hand+p_quantity,
  status=CASE WHEN status='depleted' THEN 'available' ELSE status END,updated_at=now() WHERE id=v_lot.id;
 INSERT INTO hospital.general_stock_movements(organization_id,facility_id,item_id,lot_id,location_id,movement_type,quantity_delta,unit_cost,source_type,source_id,idempotency_key,reason)
 VALUES(p_organization_id,v_lot.facility_id,v_lot.item_id,v_lot.id,v_lot.location_id,'return',p_quantity,
  v_lot.unit_cost,'issue_return',v_issue.id,p_idempotency_key,trim(p_reason))
 RETURNING * INTO v_move;
 RETURN jsonb_build_object('movement_id',v_move.id,'source_movement_id',v_issue.id,'quantity_returned',p_quantity,'status','returned');
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_return(uuid,uuid,uuid,numeric,text,text) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_return(uuid,uuid,uuid,numeric,text,text) TO authenticated;

COMMIT;
 THEN
  RAISE EXCEPTION 'Quantidade, motivo e chave de operacao obrigatorios.' USING errcode='22023';
 END IF;
 SELECT * INTO v_move FROM hospital.general_stock_movements WHERE organization_id=p_organization_id AND idempotency_key=p_idempotency_key;
 IF FOUND THEN
  IF NOT core.has_facility_department_access(p_organization_id,v_move.facility_id,
   (SELECT department_id FROM hospital.general_stock_locations WHERE id=v_move.location_id AND organization_id=p_organization_id)) THEN
   RAISE EXCEPTION 'Operacao fora do ambito de acesso.' USING errcode='42501';
  END IF;
  IF v_move.lot_id<>p_lot_id
  OR v_move.movement_type<>CASE WHEN p_release THEN 'release_quarantine' ELSE 'quarantine' END
  OR abs(v_move.quantity_delta)<>p_quantity THEN
   RAISE EXCEPTION 'A chave de idempotencia ja foi usada com parametros diferentes.' USING errcode='22023';
  END IF;
  RETURN jsonb_build_object('movement_id',v_move.id,'status','already_processed');
 END IF;
 SELECT * INTO v_lot FROM hospital.general_stock_lots WHERE id=p_lot_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND OR NOT core.has_facility_department_access(p_organization_id,v_lot.facility_id,
  (SELECT department_id FROM hospital.general_stock_locations WHERE id=v_lot.location_id AND organization_id=p_organization_id)) THEN
  RAISE EXCEPTION 'Lote inexistente ou fora do ambito de acesso.' USING errcode='42501';
 END IF;
 IF p_release THEN
  IF v_lot.quantity_quarantine<p_quantity THEN RAISE EXCEPTION 'Quantidade superior ao saldo em quarentena.' USING errcode='55000'; END IF;
  UPDATE hospital.general_stock_lots SET quantity_quarantine=quantity_quarantine-p_quantity,
   status=CASE WHEN status='quarantine' AND quantity_quarantine-p_quantity=0 THEN 'available' ELSE status END,
   updated_at=now() WHERE id=v_lot.id;
  v_type:='release_quarantine';
 ELSE
  IF v_lot.status NOT IN ('available','quarantine')
  OR v_lot.quantity_on_hand-v_lot.quantity_reserved-v_lot.quantity_quarantine<p_quantity THEN
   RAISE EXCEPTION 'Quantidade indisponivel para quarentena.' USING errcode='55000';
  END IF;
  UPDATE hospital.general_stock_lots SET quantity_quarantine=quantity_quarantine+p_quantity,
   status=CASE WHEN quantity_quarantine+p_quantity=quantity_on_hand THEN 'quarantine' ELSE status END,
   updated_at=now() WHERE id=v_lot.id;
  v_type:='quarantine';
 END IF;
 INSERT INTO hospital.general_stock_movements(organization_id,facility_id,item_id,lot_id,location_id,movement_type,quantity_delta,unit_cost,source_type,source_id,idempotency_key,reason)
 VALUES(p_organization_id,v_lot.facility_id,v_lot.item_id,v_lot.id,v_lot.location_id,v_type,
  CASE WHEN p_release THEN p_quantity ELSE -p_quantity END,v_lot.unit_cost,'quarantine',v_lot.id,p_idempotency_key,trim(p_reason))
 RETURNING * INTO v_move;
 RETURN jsonb_build_object('movement_id',v_move.id,'movement_type',v_type,'quantity',p_quantity);
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_quarantine(uuid,uuid,numeric,text,boolean,text) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_quarantine(uuid,uuid,numeric,text,boolean,text) TO authenticated;


CREATE OR REPLACE FUNCTION public.api_general_stock_return(
 p_organization_id uuid,p_lot_id uuid,p_source_movement_id uuid,p_quantity numeric,p_reason text,p_idempotency_key text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,hospital,core AS $$
DECLARE v_lot hospital.general_stock_lots%rowtype; v_issue hospital.general_stock_movements%rowtype;
 v_move hospital.general_stock_movements%rowtype; v_already_returned numeric;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTHENTICATION_REQUIRED' USING errcode='28000'; END IF;
 IF NOT core.password_rotation_access_allowed() THEN RAISE EXCEPTION 'PASSWORD_UPDATE_REQUIRED' USING errcode='42501'; END IF;
 IF auth.uid() IS NULL OR NOT core.has_org_permission(p_organization_id,'inventory.general.return.manage') THEN
  RAISE EXCEPTION 'Sem permissao para devolucoes.' USING errcode='42501';
 END IF;
 IF p_quantity IS NULL OR p_quantity<=0 OR p_source_movement_id IS NULL OR length(trim(coalesce(p_reason,'')))<3
 OR p_idempotency_key !~ '^[A-Za-z0-9._:-]{8,120}$' THEN
  RAISE EXCEPTION 'Quantidade, movimento de origem, motivo e chave de operacao obrigatorios.' USING errcode='22023';
 END IF;
 SELECT * INTO v_move FROM hospital.general_stock_movements WHERE organization_id=p_organization_id AND idempotency_key=p_idempotency_key;
 IF FOUND THEN
  IF NOT core.has_facility_department_access(p_organization_id,v_move.facility_id,
   (SELECT department_id FROM hospital.general_stock_locations WHERE id=v_move.location_id AND organization_id=p_organization_id)) THEN
   RAISE EXCEPTION 'Operacao fora do ambito de acesso.' USING errcode='42501';
  END IF;
  IF v_move.movement_type<>'return' OR v_move.lot_id<>p_lot_id
  OR v_move.source_id<>p_source_movement_id OR v_move.quantity_delta<>p_quantity THEN
   RAISE EXCEPTION 'A chave de idempotencia ja foi usada com parametros diferentes.' USING errcode='22023';
  END IF;
  RETURN jsonb_build_object('movement_id',v_move.id,'status','already_processed');
 END IF;
 SELECT * INTO v_lot FROM hospital.general_stock_lots WHERE id=p_lot_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND OR NOT core.has_facility_department_access(p_organization_id,v_lot.facility_id,
  (SELECT department_id FROM hospital.general_stock_locations WHERE id=v_lot.location_id AND organization_id=p_organization_id)) THEN
  RAISE EXCEPTION 'Lote inexistente ou fora do ambito de acesso.' USING errcode='42501';
 END IF;
 IF v_lot.expiry_date IS NOT NULL AND v_lot.expiry_date<current_date THEN
  RAISE EXCEPTION 'Nao e permitido devolver para stock disponivel um lote expirado.' USING errcode='55000';
 END IF;
 SELECT * INTO v_issue FROM hospital.general_stock_movements
 WHERE id=p_source_movement_id AND organization_id=p_organization_id AND lot_id=p_lot_id
 AND movement_type='issue' AND quantity_delta<0 FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Movimento de saida original nao encontrado.' USING errcode='P0002'; END IF;
 SELECT coalesce(sum(quantity_delta),0) INTO v_already_returned FROM hospital.general_stock_movements
 WHERE organization_id=p_organization_id AND movement_type='return' AND source_type='issue_return' AND source_id=v_issue.id;
 IF p_quantity>abs(v_issue.quantity_delta)-v_already_returned THEN
  RAISE EXCEPTION 'A quantidade devolvida excede a quantidade ainda nao devolvida da saida original.' USING errcode='55000';
 END IF;
 UPDATE hospital.general_stock_lots SET quantity_on_hand=quantity_on_hand+p_quantity,
  status=CASE WHEN status='depleted' THEN 'available' ELSE status END,updated_at=now() WHERE id=v_lot.id;
 INSERT INTO hospital.general_stock_movements(organization_id,facility_id,item_id,lot_id,location_id,movement_type,quantity_delta,unit_cost,source_type,source_id,idempotency_key,reason)
 VALUES(p_organization_id,v_lot.facility_id,v_lot.item_id,v_lot.id,v_lot.location_id,'return',p_quantity,
  v_lot.unit_cost,'issue_return',v_issue.id,p_idempotency_key,trim(p_reason))
 RETURNING * INTO v_move;
 RETURN jsonb_build_object('movement_id',v_move.id,'source_movement_id',v_issue.id,'quantity_returned',p_quantity,'status','returned');
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_return(uuid,uuid,uuid,numeric,text,text) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_return(uuid,uuid,uuid,numeric,text,text) TO authenticated;

COMMIT;
 THEN
  RAISE EXCEPTION 'Quantidade, movimento de origem, motivo e chave de operacao obrigatorios.' USING errcode='22023';
 END IF;
 SELECT * INTO v_move FROM hospital.general_stock_movements WHERE organization_id=p_organization_id AND idempotency_key=p_idempotency_key;
 IF FOUND THEN
  IF NOT core.has_facility_department_access(p_organization_id,v_move.facility_id,
   (SELECT department_id FROM hospital.general_stock_locations WHERE id=v_move.location_id AND organization_id=p_organization_id)) THEN
   RAISE EXCEPTION 'Operacao fora do ambito de acesso.' USING errcode='42501';
  END IF;
  IF v_move.movement_type<>'return' OR v_move.lot_id<>p_lot_id
  OR v_move.source_id<>p_source_movement_id OR v_move.quantity_delta<>p_quantity THEN
   RAISE EXCEPTION 'A chave de idempotencia ja foi usada com parametros diferentes.' USING errcode='22023';
  END IF;
  RETURN jsonb_build_object('movement_id',v_move.id,'status','already_processed');
 END IF;
 SELECT * INTO v_lot FROM hospital.general_stock_lots WHERE id=p_lot_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND OR NOT core.has_facility_department_access(p_organization_id,v_lot.facility_id,
  (SELECT department_id FROM hospital.general_stock_locations WHERE id=v_lot.location_id AND organization_id=p_organization_id)) THEN
  RAISE EXCEPTION 'Lote inexistente ou fora do ambito de acesso.' USING errcode='42501';
 END IF;
 IF v_lot.expiry_date IS NOT NULL AND v_lot.expiry_date<current_date THEN
  RAISE EXCEPTION 'Nao e permitido devolver para stock disponivel um lote expirado.' USING errcode='55000';
 END IF;
 SELECT * INTO v_issue FROM hospital.general_stock_movements
 WHERE id=p_source_movement_id AND organization_id=p_organization_id AND lot_id=p_lot_id
 AND movement_type='issue' AND quantity_delta<0 FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Movimento de saida original nao encontrado.' USING errcode='P0002'; END IF;
 SELECT coalesce(sum(quantity_delta),0) INTO v_already_returned FROM hospital.general_stock_movements
 WHERE organization_id=p_organization_id AND movement_type='return' AND source_type='issue_return' AND source_id=v_issue.id;
 IF p_quantity>abs(v_issue.quantity_delta)-v_already_returned THEN
  RAISE EXCEPTION 'A quantidade devolvida excede a quantidade ainda nao devolvida da saida original.' USING errcode='55000';
 END IF;
 UPDATE hospital.general_stock_lots SET quantity_on_hand=quantity_on_hand+p_quantity,
  status=CASE WHEN status='depleted' THEN 'available' ELSE status END,updated_at=now() WHERE id=v_lot.id;
 INSERT INTO hospital.general_stock_movements(organization_id,facility_id,item_id,lot_id,location_id,movement_type,quantity_delta,unit_cost,source_type,source_id,idempotency_key,reason)
 VALUES(p_organization_id,v_lot.facility_id,v_lot.item_id,v_lot.id,v_lot.location_id,'return',p_quantity,
  v_lot.unit_cost,'issue_return',v_issue.id,p_idempotency_key,trim(p_reason))
 RETURNING * INTO v_move;
 RETURN jsonb_build_object('movement_id',v_move.id,'source_movement_id',v_issue.id,'quantity_returned',p_quantity,'status','returned');
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_return(uuid,uuid,uuid,numeric,text,text) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_return(uuid,uuid,uuid,numeric,text,text) TO authenticated;

COMMIT;
 THEN
  RAISE EXCEPTION 'Quantidade, motivo e chave de operacao obrigatorios.' USING errcode='22023';
 END IF;
 SELECT * INTO v_move FROM hospital.general_stock_movements WHERE organization_id=p_organization_id AND idempotency_key=p_idempotency_key;
 IF FOUND THEN
  IF NOT core.has_facility_department_access(p_organization_id,v_move.facility_id,
   (SELECT department_id FROM hospital.general_stock_locations WHERE id=v_move.location_id AND organization_id=p_organization_id)) THEN
   RAISE EXCEPTION 'Operacao fora do ambito de acesso.' USING errcode='42501';
  END IF;
  IF v_move.lot_id<>p_lot_id
  OR v_move.movement_type<>CASE WHEN p_release THEN 'release_quarantine' ELSE 'quarantine' END
  OR abs(v_move.quantity_delta)<>p_quantity THEN
   RAISE EXCEPTION 'A chave de idempotencia ja foi usada com parametros diferentes.' USING errcode='22023';
  END IF;
  RETURN jsonb_build_object('movement_id',v_move.id,'status','already_processed');
 END IF;
 SELECT * INTO v_lot FROM hospital.general_stock_lots WHERE id=p_lot_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND OR NOT core.has_facility_department_access(p_organization_id,v_lot.facility_id,
  (SELECT department_id FROM hospital.general_stock_locations WHERE id=v_lot.location_id AND organization_id=p_organization_id)) THEN
  RAISE EXCEPTION 'Lote inexistente ou fora do ambito de acesso.' USING errcode='42501';
 END IF;
 IF p_release THEN
  IF v_lot.quantity_quarantine<p_quantity THEN RAISE EXCEPTION 'Quantidade superior ao saldo em quarentena.' USING errcode='55000'; END IF;
  UPDATE hospital.general_stock_lots SET quantity_quarantine=quantity_quarantine-p_quantity,
   status=CASE WHEN status='quarantine' AND quantity_quarantine-p_quantity=0 THEN 'available' ELSE status END,
   updated_at=now() WHERE id=v_lot.id;
  v_type:='release_quarantine';
 ELSE
  IF v_lot.status NOT IN ('available','quarantine')
  OR v_lot.quantity_on_hand-v_lot.quantity_reserved-v_lot.quantity_quarantine<p_quantity THEN
   RAISE EXCEPTION 'Quantidade indisponivel para quarentena.' USING errcode='55000';
  END IF;
  UPDATE hospital.general_stock_lots SET quantity_quarantine=quantity_quarantine+p_quantity,
   status=CASE WHEN quantity_quarantine+p_quantity=quantity_on_hand THEN 'quarantine' ELSE status END,
   updated_at=now() WHERE id=v_lot.id;
  v_type:='quarantine';
 END IF;
 INSERT INTO hospital.general_stock_movements(organization_id,facility_id,item_id,lot_id,location_id,movement_type,quantity_delta,unit_cost,source_type,source_id,idempotency_key,reason)
 VALUES(p_organization_id,v_lot.facility_id,v_lot.item_id,v_lot.id,v_lot.location_id,v_type,
  CASE WHEN p_release THEN p_quantity ELSE -p_quantity END,v_lot.unit_cost,'quarantine',v_lot.id,p_idempotency_key,trim(p_reason))
 RETURNING * INTO v_move;
 RETURN jsonb_build_object('movement_id',v_move.id,'movement_type',v_type,'quantity',p_quantity);
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_quarantine(uuid,uuid,numeric,text,boolean,text) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_quarantine(uuid,uuid,numeric,text,boolean,text) TO authenticated;


CREATE OR REPLACE FUNCTION public.api_general_stock_return(
 p_organization_id uuid,p_lot_id uuid,p_source_movement_id uuid,p_quantity numeric,p_reason text,p_idempotency_key text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,hospital,core AS $$
DECLARE v_lot hospital.general_stock_lots%rowtype; v_issue hospital.general_stock_movements%rowtype;
 v_move hospital.general_stock_movements%rowtype; v_already_returned numeric;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTHENTICATION_REQUIRED' USING errcode='28000'; END IF;
 IF NOT core.password_rotation_access_allowed() THEN RAISE EXCEPTION 'PASSWORD_UPDATE_REQUIRED' USING errcode='42501'; END IF;
 IF auth.uid() IS NULL OR NOT core.has_org_permission(p_organization_id,'inventory.general.return.manage') THEN
  RAISE EXCEPTION 'Sem permissao para devolucoes.' USING errcode='42501';
 END IF;
 IF p_quantity IS NULL OR p_quantity<=0 OR p_source_movement_id IS NULL OR length(trim(coalesce(p_reason,'')))<3
 OR p_idempotency_key !~ '^[A-Za-z0-9._:-]{8,120}$' THEN
  RAISE EXCEPTION 'Quantidade, movimento de origem, motivo e chave de operacao obrigatorios.' USING errcode='22023';
 END IF;
 SELECT * INTO v_move FROM hospital.general_stock_movements WHERE organization_id=p_organization_id AND idempotency_key=p_idempotency_key;
 IF FOUND THEN
  IF NOT core.has_facility_department_access(p_organization_id,v_move.facility_id,
   (SELECT department_id FROM hospital.general_stock_locations WHERE id=v_move.location_id AND organization_id=p_organization_id)) THEN
   RAISE EXCEPTION 'Operacao fora do ambito de acesso.' USING errcode='42501';
  END IF;
  IF v_move.movement_type<>'return' OR v_move.lot_id<>p_lot_id
  OR v_move.source_id<>p_source_movement_id OR v_move.quantity_delta<>p_quantity THEN
   RAISE EXCEPTION 'A chave de idempotencia ja foi usada com parametros diferentes.' USING errcode='22023';
  END IF;
  RETURN jsonb_build_object('movement_id',v_move.id,'status','already_processed');
 END IF;
 SELECT * INTO v_lot FROM hospital.general_stock_lots WHERE id=p_lot_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND OR NOT core.has_facility_department_access(p_organization_id,v_lot.facility_id,
  (SELECT department_id FROM hospital.general_stock_locations WHERE id=v_lot.location_id AND organization_id=p_organization_id)) THEN
  RAISE EXCEPTION 'Lote inexistente ou fora do ambito de acesso.' USING errcode='42501';
 END IF;
 IF v_lot.expiry_date IS NOT NULL AND v_lot.expiry_date<current_date THEN
  RAISE EXCEPTION 'Nao e permitido devolver para stock disponivel um lote expirado.' USING errcode='55000';
 END IF;
 SELECT * INTO v_issue FROM hospital.general_stock_movements
 WHERE id=p_source_movement_id AND organization_id=p_organization_id AND lot_id=p_lot_id
 AND movement_type='issue' AND quantity_delta<0 FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Movimento de saida original nao encontrado.' USING errcode='P0002'; END IF;
 SELECT coalesce(sum(quantity_delta),0) INTO v_already_returned FROM hospital.general_stock_movements
 WHERE organization_id=p_organization_id AND movement_type='return' AND source_type='issue_return' AND source_id=v_issue.id;
 IF p_quantity>abs(v_issue.quantity_delta)-v_already_returned THEN
  RAISE EXCEPTION 'A quantidade devolvida excede a quantidade ainda nao devolvida da saida original.' USING errcode='55000';
 END IF;
 UPDATE hospital.general_stock_lots SET quantity_on_hand=quantity_on_hand+p_quantity,
  status=CASE WHEN status='depleted' THEN 'available' ELSE status END,updated_at=now() WHERE id=v_lot.id;
 INSERT INTO hospital.general_stock_movements(organization_id,facility_id,item_id,lot_id,location_id,movement_type,quantity_delta,unit_cost,source_type,source_id,idempotency_key,reason)
 VALUES(p_organization_id,v_lot.facility_id,v_lot.item_id,v_lot.id,v_lot.location_id,'return',p_quantity,
  v_lot.unit_cost,'issue_return',v_issue.id,p_idempotency_key,trim(p_reason))
 RETURNING * INTO v_move;
 RETURN jsonb_build_object('movement_id',v_move.id,'source_movement_id',v_issue.id,'quantity_returned',p_quantity,'status','returned');
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_return(uuid,uuid,uuid,numeric,text,text) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_return(uuid,uuid,uuid,numeric,text,text) TO authenticated;

COMMIT;
