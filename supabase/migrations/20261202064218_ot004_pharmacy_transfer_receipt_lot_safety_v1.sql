-- OT-004 hardening: preserve quarantined/recalled destination lot states
-- and detect lot-number collisions with a different expiry date.
CREATE OR REPLACE FUNCTION public.api_pharmacy_receive_transfer_item(
  p_organization_id uuid,p_transfer_id uuid,p_transfer_item_id uuid,p_quantity numeric
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$
DECLARE v_user uuid:=auth.uid(); v_t pharmacy.stock_transfers%ROWTYPE; v_i pharmacy.stock_transfer_items%ROWTYPE;
  v_src pharmacy.stock_lots%ROWTYPE; v_dst pharmacy.stock_locations%ROWTYPE;
  v_existing pharmacy.stock_lots%ROWTYPE; v_dest_lot_id uuid; v_remaining numeric; v_result jsonb;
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
  SELECT * INTO v_existing FROM pharmacy.stock_lots
   WHERE organization_id=p_organization_id AND facility_id=v_dst.facility_id
     AND stock_location_id=v_dst.id AND medication_id=v_i.medication_id AND lot_number=v_src.lot_number
   FOR UPDATE;
  IF v_existing.id IS NOT NULL AND v_existing.expiry_date<>v_src.expiry_date THEN
    RAISE EXCEPTION 'Já existe no destino um lote com o mesmo número e validade diferente. Exija reconciliação manual.';
  END IF;
  IF v_existing.id IS NULL THEN
    INSERT INTO pharmacy.stock_lots(organization_id,facility_id,stock_location_id,medication_id,supplier_id,lot_number,expiry_date,quantity_received,quantity_available,unit_cost,currency_code,receipt_reference,status,created_by)
    VALUES(p_organization_id,v_dst.facility_id,v_dst.id,v_i.medication_id,v_src.supplier_id,v_src.lot_number,v_src.expiry_date,p_quantity,
      CASE WHEN v_src.expiry_date>current_date THEN p_quantity ELSE 0 END,v_src.unit_cost,'AOA','Transferência '||v_t.transfer_number,
      CASE WHEN v_src.expiry_date>current_date THEN 'available' ELSE 'expired' END,v_user)
    RETURNING id INTO v_dest_lot_id;
  ELSE
    v_dest_lot_id:=v_existing.id;
    UPDATE pharmacy.stock_lots SET quantity_received=quantity_received+p_quantity,
      quantity_available=quantity_available+CASE
        WHEN v_src.expiry_date>current_date AND status IN ('available','depleted') THEN p_quantity ELSE 0 END,
      status=CASE
        WHEN v_src.expiry_date<=current_date THEN 'expired'
        WHEN status IN ('recalled','quarantined') THEN status
        WHEN status IN ('available','depleted') AND quantity_available+ p_quantity>0 THEN 'available'
        ELSE status END,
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
