-- OT-004: traceable stock transfers between pharmacy storage locations.
-- Draft -> dispatched -> partially_received -> received. Dispatch and receipt
-- each update stock and append ledger movements in the same transaction.

CREATE TABLE IF NOT EXISTS pharmacy.stock_transfers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL REFERENCES core.organizations(id),
  transfer_number text NOT NULL,
  source_location_id uuid NOT NULL REFERENCES pharmacy.stock_locations(id),
  destination_location_id uuid NOT NULL REFERENCES pharmacy.stock_locations(id),
  status text NOT NULL DEFAULT 'draft'
    CHECK (status IN ('draft','dispatched','partially_received','received','cancelled')),
  notes text,
  created_by uuid NOT NULL REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  dispatched_by uuid REFERENCES auth.users(id),
  dispatched_at timestamptz,
  last_received_by uuid REFERENCES auth.users(id),
  last_received_at timestamptz,
  UNIQUE (organization_id, transfer_number),
  CHECK (source_location_id <> destination_location_id)
);

CREATE TABLE IF NOT EXISTS pharmacy.stock_transfer_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL REFERENCES core.organizations(id),
  transfer_id uuid NOT NULL REFERENCES pharmacy.stock_transfers(id) ON DELETE RESTRICT,
  source_stock_lot_id uuid NOT NULL REFERENCES pharmacy.stock_lots(id),
  destination_stock_lot_id uuid REFERENCES pharmacy.stock_lots(id),
  medication_id uuid NOT NULL REFERENCES pharmacy.medications(id),
  quantity_requested numeric NOT NULL CHECK (quantity_requested > 0),
  quantity_dispatched numeric NOT NULL DEFAULT 0 CHECK (quantity_dispatched >= 0),
  quantity_received numeric NOT NULL DEFAULT 0 CHECK (quantity_received >= 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (quantity_received <= quantity_dispatched),
  UNIQUE (transfer_id, source_stock_lot_id)
);

CREATE INDEX IF NOT EXISTS stock_transfers_org_created_idx
  ON pharmacy.stock_transfers (organization_id, created_at DESC);
CREATE INDEX IF NOT EXISTS stock_transfer_items_transfer_idx
  ON pharmacy.stock_transfer_items (transfer_id);

ALTER TABLE pharmacy.stock_transfers ENABLE ROW LEVEL SECURITY;
ALTER TABLE pharmacy.stock_transfers FORCE ROW LEVEL SECURITY;
ALTER TABLE pharmacy.stock_transfer_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE pharmacy.stock_transfer_items FORCE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS stock_transfers_read_scoped ON pharmacy.stock_transfers;
CREATE POLICY stock_transfers_read_scoped ON pharmacy.stock_transfers
FOR SELECT TO authenticated
USING (
  core.has_org_permission(stock_transfers.organization_id,'pharmacy.read')
  AND EXISTS (
    SELECT 1 FROM pharmacy.stock_locations src
    WHERE src.id=source_location_id
      AND core.has_facility_department_access(stock_transfers.organization_id,src.facility_id,src.department_id)
  )
);

DROP POLICY IF EXISTS stock_transfer_items_read_scoped ON pharmacy.stock_transfer_items;
CREATE POLICY stock_transfer_items_read_scoped ON pharmacy.stock_transfer_items
FOR SELECT TO authenticated
USING (
  core.has_org_permission(stock_transfer_items.organization_id,'pharmacy.read')
  AND EXISTS (
    SELECT 1 FROM pharmacy.stock_transfers t
    JOIN pharmacy.stock_locations src ON src.id=t.source_location_id
    WHERE t.id=transfer_id
      AND core.has_facility_department_access(stock_transfer_items.organization_id,src.facility_id,src.department_id)
  )
);

GRANT SELECT ON pharmacy.stock_transfers, pharmacy.stock_transfer_items TO authenticated;

CREATE OR REPLACE FUNCTION public.api_pharmacy_list_transfers(p_organization_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$
DECLARE v_result jsonb;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required' USING errcode='28000'; END IF;
  IF NOT core.has_org_permission(p_organization_id,'pharmacy.read') THEN
    RAISE EXCEPTION 'Pharmacy read permission required' USING errcode='42501';
  END IF;
  SELECT coalesce(jsonb_agg(
    to_jsonb(t) || jsonb_build_object(
      'source_location_name',src.location_name,
      'destination_location_name',dst.location_name,
      'source_facility_id',src.facility_id,
      'destination_facility_id',dst.facility_id,
      'items',(SELECT coalesce(jsonb_agg(
        to_jsonb(i)||jsonb_build_object(
          'medication_name',m.generic_name,
          'strength',m.strength,
          'unit_of_measure',m.unit_of_measure,
          'lot_number',sl.lot_number,
          'expiry_date',sl.expiry_date,
          'quantity_available_at_source',sl.quantity_available
        ) ORDER BY m.generic_name
      ),'[]'::jsonb)
      FROM pharmacy.stock_transfer_items i
      JOIN pharmacy.medications m ON m.id=i.medication_id
      JOIN pharmacy.stock_lots sl ON sl.id=i.source_stock_lot_id
      WHERE i.transfer_id=t.id)
    ) ORDER BY t.created_at DESC
  ),'[]'::jsonb) INTO v_result
  FROM pharmacy.stock_transfers t
  JOIN pharmacy.stock_locations src ON src.id=t.source_location_id
  JOIN pharmacy.stock_locations dst ON dst.id=t.destination_location_id
  WHERE t.organization_id=p_organization_id
    AND core.has_facility_department_access(p_organization_id,src.facility_id,src.department_id)
    AND core.has_facility_department_access(p_organization_id,dst.facility_id,dst.department_id);
  RETURN v_result;
END
$fn$;

CREATE OR REPLACE FUNCTION public.api_pharmacy_create_transfer(
  p_organization_id uuid,p_source_location_id uuid,p_destination_location_id uuid,
  p_items jsonb,p_notes text DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$
DECLARE v_user uuid:=auth.uid(); v_source pharmacy.stock_locations%ROWTYPE;
  v_dest pharmacy.stock_locations%ROWTYPE; v_id uuid; v_number text; v_item jsonb;
  v_lot pharmacy.stock_lots%ROWTYPE; v_qty numeric; v_count integer:=0;
BEGIN
  IF v_user IS NULL THEN RAISE EXCEPTION 'Authentication required' USING errcode='28000'; END IF;
  IF NOT core.has_org_permission(p_organization_id,'pharmacy.stock.manage') THEN
    RAISE EXCEPTION 'Stock transfer permission required' USING errcode='42501';
  END IF;
  IF jsonb_typeof(p_items)<>'array' OR jsonb_array_length(p_items)=0 THEN
    RAISE EXCEPTION 'Adicione pelo menos um lote à transferência';
  END IF;
  SELECT * INTO v_source FROM pharmacy.stock_locations
    WHERE id=p_source_location_id AND organization_id=p_organization_id AND status='active';
  SELECT * INTO v_dest FROM pharmacy.stock_locations
    WHERE id=p_destination_location_id AND organization_id=p_organization_id AND status='active';
  IF v_source.id IS NULL OR v_dest.id IS NULL OR v_source.id=v_dest.id THEN
    RAISE EXCEPTION 'Locais de origem e destino inválidos';
  END IF;
  IF NOT core.has_facility_department_access(p_organization_id,v_source.facility_id,v_source.department_id)
     OR NOT core.has_facility_department_access(p_organization_id,v_dest.facility_id,v_dest.department_id) THEN
    RAISE EXCEPTION 'Sem acesso aos dois locais da transferência' USING errcode='42501';
  END IF;
  v_number:='TRF-'||to_char(clock_timestamp(),'YYYYMMDD-HH24MISS')||'-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,5));
  INSERT INTO pharmacy.stock_transfers(organization_id,transfer_number,source_location_id,destination_location_id,notes,created_by)
  VALUES(p_organization_id,v_number,p_source_location_id,p_destination_location_id,nullif(btrim(p_notes),''),v_user)
  RETURNING id INTO v_id;
  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items)
  LOOP
    v_qty:=nullif(v_item->>'quantity','')::numeric;
    IF v_qty IS NULL OR v_qty<=0 THEN RAISE EXCEPTION 'Quantidade inválida'; END IF;
    SELECT * INTO v_lot FROM pharmacy.stock_lots
      WHERE id=(v_item->>'stock_lot_id')::uuid
        AND organization_id=p_organization_id
        AND stock_location_id=p_source_location_id
      FOR UPDATE;
    IF v_lot.id IS NULL OR v_lot.status<>'available' OR v_lot.expiry_date<=current_date
       OR v_lot.quantity_available<v_qty THEN
      RAISE EXCEPTION 'Lote sem saldo disponível, expirado ou fora do local de origem';
    END IF;
    INSERT INTO pharmacy.stock_transfer_items(organization_id,transfer_id,source_stock_lot_id,medication_id,quantity_requested)
    VALUES(p_organization_id,v_id,v_lot.id,v_lot.medication_id,v_qty);
    v_count:=v_count+1;
  END LOOP;
  IF v_count=0 THEN RAISE EXCEPTION 'Transferência sem artigos'; END IF;
  RETURN v_id;
END
$fn$;

CREATE OR REPLACE FUNCTION public.api_pharmacy_dispatch_transfer(p_organization_id uuid,p_transfer_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$
DECLARE v_user uuid:=auth.uid(); v_t pharmacy.stock_transfers%ROWTYPE; v_i record; v_result jsonb;
BEGIN
  IF v_user IS NULL THEN RAISE EXCEPTION 'Authentication required' USING errcode='28000'; END IF;
  IF NOT core.has_org_permission(p_organization_id,'pharmacy.stock.manage') THEN
    RAISE EXCEPTION 'Stock transfer permission required' USING errcode='42501';
  END IF;
  SELECT * INTO v_t FROM pharmacy.stock_transfers
   WHERE id=p_transfer_id AND organization_id=p_organization_id FOR UPDATE;
  IF v_t.id IS NULL OR v_t.status<>'draft' THEN RAISE EXCEPTION 'Só é possível expedir transferências em rascunho'; END IF;
  IF NOT EXISTS (SELECT 1 FROM pharmacy.stock_locations l WHERE l.id=v_t.source_location_id
    AND core.has_facility_department_access(p_organization_id,l.facility_id,l.department_id)) THEN
    RAISE EXCEPTION 'Sem acesso ao local de origem' USING errcode='42501';
  END IF;
  FOR v_i IN SELECT i.*,sl.facility_id,sl.stock_location_id,sl.quantity_available,sl.expiry_date,sl.status lot_status
    FROM pharmacy.stock_transfer_items i JOIN pharmacy.stock_lots sl ON sl.id=i.source_stock_lot_id
    WHERE i.transfer_id=v_t.id FOR UPDATE OF sl,i
  LOOP
    IF v_i.lot_status<>'available' OR v_i.expiry_date<=current_date OR v_i.quantity_available<v_i.quantity_requested THEN
      RAISE EXCEPTION 'Saldo do lote % insuficiente ou lote expirado',v_i.source_stock_lot_id;
    END IF;
    UPDATE pharmacy.stock_lots SET quantity_available=quantity_available-v_i.quantity_requested,
      status=CASE WHEN quantity_available-v_i.quantity_requested=0 THEN 'depleted' ELSE status END,
      updated_at=now() WHERE id=v_i.source_stock_lot_id;
    INSERT INTO pharmacy.stock_movements(organization_id,facility_id,stock_location_id,stock_lot_id,medication_id,movement_type,quantity_delta,reference_type,reference_id,reason,performed_by)
    VALUES(p_organization_id,v_i.facility_id,v_i.stock_location_id,v_i.source_stock_lot_id,v_i.medication_id,'transfer_out',-v_i.quantity_requested,'stock_transfer',v_t.id,'Expedição para transferência '||v_t.transfer_number,v_user);
    UPDATE pharmacy.stock_transfer_items SET quantity_dispatched=v_i.quantity_requested WHERE id=v_i.id;
  END LOOP;
  UPDATE pharmacy.stock_transfers SET status='dispatched',dispatched_by=v_user,dispatched_at=now() WHERE id=v_t.id;
  SELECT to_jsonb(t) INTO v_result FROM pharmacy.stock_transfers t WHERE t.id=v_t.id;
  RETURN v_result;
END
$fn$;

CREATE OR REPLACE FUNCTION public.api_pharmacy_receive_transfer_item(
  p_organization_id uuid,p_transfer_id uuid,p_transfer_item_id uuid,p_quantity numeric
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$
DECLARE v_user uuid:=auth.uid(); v_t pharmacy.stock_transfers%ROWTYPE; v_i pharmacy.stock_transfer_items%ROWTYPE;
  v_src pharmacy.stock_lots%ROWTYPE; v_dst pharmacy.stock_locations%ROWTYPE;
  v_dest_lot_id uuid; v_remaining numeric; v_available numeric; v_result jsonb;
BEGIN
  IF v_user IS NULL THEN RAISE EXCEPTION 'Authentication required' USING errcode='28000'; END IF;
  IF NOT core.has_org_permission(p_organization_id,'pharmacy.stock.manage') THEN
    RAISE EXCEPTION 'Stock transfer permission required' USING errcode='42501';
  END IF;
  IF p_quantity IS NULL OR p_quantity<=0 THEN RAISE EXCEPTION 'Quantidade recebida inválida'; END IF;
  SELECT * INTO v_t FROM pharmacy.stock_transfers WHERE id=p_transfer_id
    AND organization_id=p_organization_id FOR UPDATE;
  IF v_t.id IS NULL OR v_t.status NOT IN ('dispatched','partially_received') THEN
    RAISE EXCEPTION 'Transferência não está disponível para recepção';
  END IF;
  SELECT * INTO v_dst FROM pharmacy.stock_locations WHERE id=v_t.destination_location_id;
  IF NOT core.has_facility_department_access(p_organization_id,v_dst.facility_id,v_dst.department_id) THEN
    RAISE EXCEPTION 'Sem acesso ao local de destino' USING errcode='42501';
  END IF;
  SELECT * INTO v_i FROM pharmacy.stock_transfer_items WHERE id=p_transfer_item_id AND transfer_id=v_t.id FOR UPDATE;
  IF v_i.id IS NULL THEN RAISE EXCEPTION 'Artigo de transferência não encontrado'; END IF;
  v_remaining:=v_i.quantity_dispatched-v_i.quantity_received;
  IF p_quantity>v_remaining OR v_remaining<=0 THEN RAISE EXCEPTION 'Quantidade excede o saldo em trânsito (%)',v_remaining; END IF;
  SELECT * INTO v_src FROM pharmacy.stock_lots WHERE id=v_i.source_stock_lot_id;
  SELECT id,quantity_available INTO v_dest_lot_id,v_available FROM pharmacy.stock_lots
   WHERE organization_id=p_organization_id AND facility_id=v_dst.facility_id
     AND stock_location_id=v_dst.id AND medication_id=v_i.medication_id AND lot_number=v_src.lot_number
     AND expiry_date=v_src.expiry_date FOR UPDATE;
  IF v_dest_lot_id IS NULL THEN
    INSERT INTO pharmacy.stock_lots(organization_id,facility_id,stock_location_id,medication_id,supplier_id,lot_number,expiry_date,quantity_received,quantity_available,unit_cost,currency_code,receipt_reference,status,created_by)
    VALUES(p_organization_id,v_dst.facility_id,v_dst.id,v_i.medication_id,v_src.supplier_id,v_src.lot_number,v_src.expiry_date,p_quantity,
      CASE WHEN v_src.expiry_date>current_date THEN p_quantity ELSE 0 END,v_src.unit_cost,'AOA','Transferência '||v_t.transfer_number,
      CASE WHEN v_src.expiry_date>current_date THEN 'available' ELSE 'expired' END,v_user)
    RETURNING id INTO v_dest_lot_id;
  ELSE
    UPDATE pharmacy.stock_lots SET quantity_received=quantity_received+p_quantity,
      quantity_available=quantity_available+CASE WHEN v_src.expiry_date>current_date THEN p_quantity ELSE 0 END,
      status=CASE WHEN v_src.expiry_date<=current_date THEN 'expired' WHEN quantity_available+ p_quantity>0 THEN 'available' ELSE status END,
      updated_at=now() WHERE id=v_dest_lot_id;
  END IF;
  INSERT INTO pharmacy.stock_movements(organization_id,facility_id,stock_location_id,stock_lot_id,medication_id,movement_type,quantity_delta,reference_type,reference_id,reason,performed_by)
  VALUES(p_organization_id,v_dst.facility_id,v_dst.id,v_dest_lot_id,v_i.medication_id,'transfer_in',p_quantity,'stock_transfer',v_t.id,'Recepção da transferência '||v_t.transfer_number,v_user);
  UPDATE pharmacy.stock_transfer_items SET quantity_received=quantity_received+p_quantity,destination_stock_lot_id=v_dest_lot_id WHERE id=v_i.id;
  UPDATE pharmacy.stock_transfers t SET
    status=CASE WHEN NOT EXISTS(SELECT 1 FROM pharmacy.stock_transfer_items x WHERE x.transfer_id=t.id AND x.quantity_received<x.quantity_dispatched) THEN 'received'
      WHEN EXISTS(SELECT 1 FROM pharmacy.stock_transfer_items x WHERE x.transfer_id=t.id AND x.quantity_received>0) THEN 'partially_received'
      ELSE 'dispatched' END,
    last_received_by=v_user,last_received_at=now()
  WHERE t.id=v_t.id;
  SELECT to_jsonb(t) INTO v_result FROM pharmacy.stock_transfers t WHERE t.id=v_t.id;
  RETURN v_result;
END
$fn$;

REVOKE ALL ON FUNCTION public.api_pharmacy_list_transfers(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.api_pharmacy_create_transfer(uuid,uuid,uuid,jsonb,text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.api_pharmacy_dispatch_transfer(uuid,uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.api_pharmacy_receive_transfer_item(uuid,uuid,uuid,numeric) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.api_pharmacy_list_transfers(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.api_pharmacy_create_transfer(uuid,uuid,uuid,jsonb,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.api_pharmacy_dispatch_transfer(uuid,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.api_pharmacy_receive_transfer_item(uuid,uuid,uuid,numeric) TO authenticated;
