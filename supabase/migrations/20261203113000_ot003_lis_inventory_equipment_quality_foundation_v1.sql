-- OT-003: LIS inventory, lot traceability, equipment and internal quality control.
CREATE TABLE clinical.diagnostic_inventory_items (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
 facility_id uuid NOT NULL REFERENCES core.facilities(id) ON DELETE RESTRICT, department_id uuid REFERENCES core.departments(id) ON DELETE RESTRICT,
 sku text NOT NULL, name text NOT NULL, category text NOT NULL CHECK(category IN ('reagent','consumable','calibrator','control','other')),
 unit text NOT NULL, minimum_stock numeric(14,3) NOT NULL DEFAULT 0 CHECK(minimum_stock>=0), active boolean NOT NULL DEFAULT true, notes text,
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id), created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(organization_id,facility_id,sku), UNIQUE(id,organization_id,facility_id));
CREATE TABLE clinical.diagnostic_inventory_lots (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
 facility_id uuid NOT NULL REFERENCES core.facilities(id) ON DELETE RESTRICT, item_id uuid NOT NULL, lot_number text NOT NULL,
 supplier_name text, received_at timestamptz NOT NULL DEFAULT now(), expiry_date date, storage_location text,
 unit_cost numeric(14,2) CHECK(unit_cost IS NULL OR unit_cost>=0), quantity_available numeric(14,3) NOT NULL DEFAULT 0 CHECK(quantity_available>=0),
 status text NOT NULL DEFAULT 'active' CHECK(status IN ('active','quarantined','expired','depleted')), notes text,
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id), created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
 FOREIGN KEY(item_id,organization_id,facility_id) REFERENCES clinical.diagnostic_inventory_items(id,organization_id,facility_id) ON DELETE RESTRICT,
 UNIQUE(item_id,lot_number), UNIQUE(id,organization_id,facility_id));
CREATE TABLE clinical.diagnostic_inventory_movements (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
 facility_id uuid NOT NULL REFERENCES core.facilities(id) ON DELETE RESTRICT, item_id uuid NOT NULL, lot_id uuid NOT NULL,
 movement_type text NOT NULL CHECK(movement_type IN ('receipt','consumption','adjustment_in','adjustment_out','waste','expired')),
 quantity numeric(14,3) NOT NULL CHECK(quantity>0), reference_type text, reference_id uuid, note text,
 actor_user_id uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id), occurred_at timestamptz NOT NULL DEFAULT now(),
 FOREIGN KEY(item_id,organization_id,facility_id) REFERENCES clinical.diagnostic_inventory_items(id,organization_id,facility_id) ON DELETE RESTRICT,
 FOREIGN KEY(lot_id,organization_id,facility_id) REFERENCES clinical.diagnostic_inventory_lots(id,organization_id,facility_id) ON DELETE RESTRICT);
CREATE TABLE clinical.diagnostic_equipment (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
 facility_id uuid NOT NULL REFERENCES core.facilities(id) ON DELETE RESTRICT, department_id uuid REFERENCES core.departments(id) ON DELETE RESTRICT,
 asset_code text NOT NULL, name text NOT NULL, manufacturer text, model text, serial_number text, location text,
 status text NOT NULL DEFAULT 'active' CHECK(status IN ('active','maintenance','out_of_service','retired')),
 installed_at date, calibration_due date, maintenance_due date, created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id),
 created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(organization_id,facility_id,asset_code), UNIQUE(id,organization_id,facility_id));
CREATE TABLE clinical.diagnostic_equipment_events (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
 facility_id uuid NOT NULL REFERENCES core.facilities(id) ON DELETE RESTRICT, equipment_id uuid NOT NULL,
 event_type text NOT NULL CHECK(event_type IN ('installation','calibration','preventive_maintenance','corrective_maintenance','inspection','repair')),
 performed_at timestamptz NOT NULL DEFAULT now(), performed_by text, provider text, certificate_reference text,
 outcome text NOT NULL CHECK(outcome IN ('passed','failed','conditional','not_applicable')), next_due date, notes text,
 actor_user_id uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id), created_at timestamptz NOT NULL DEFAULT now(),
 FOREIGN KEY(equipment_id,organization_id,facility_id) REFERENCES clinical.diagnostic_equipment(id,organization_id,facility_id) ON DELETE RESTRICT);
CREATE TABLE clinical.diagnostic_quality_control_runs (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
 facility_id uuid NOT NULL REFERENCES core.facilities(id) ON DELETE RESTRICT, equipment_id uuid, inventory_item_id uuid,
 control_name text NOT NULL, control_level text, lot_number text, observed_value numeric(14,5), target_value numeric(14,5),
 acceptable_low numeric(14,5), acceptable_high numeric(14,5), outcome text NOT NULL CHECK(outcome IN ('passed','failed','review_required')),
 corrective_action text, performed_at timestamptz NOT NULL DEFAULT now(), performed_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id),
 created_at timestamptz NOT NULL DEFAULT now(), CHECK(equipment_id IS NOT NULL OR inventory_item_id IS NOT NULL),
 FOREIGN KEY(equipment_id,organization_id,facility_id) REFERENCES clinical.diagnostic_equipment(id,organization_id,facility_id) ON DELETE RESTRICT,
 FOREIGN KEY(inventory_item_id,organization_id,facility_id) REFERENCES clinical.diagnostic_inventory_items(id,organization_id,facility_id) ON DELETE RESTRICT);

CREATE INDEX diagnostic_inventory_items_facility_idx ON clinical.diagnostic_inventory_items(organization_id,facility_id,active);
CREATE INDEX diagnostic_inventory_lots_expiry_idx ON clinical.diagnostic_inventory_lots(organization_id,facility_id,expiry_date) WHERE status='active';
CREATE INDEX diagnostic_inventory_movements_item_idx ON clinical.diagnostic_inventory_movements(organization_id,item_id,occurred_at DESC);
CREATE INDEX diagnostic_equipment_due_idx ON clinical.diagnostic_equipment(organization_id,facility_id,calibration_due,maintenance_due);
CREATE INDEX diagnostic_equipment_events_equipment_idx ON clinical.diagnostic_equipment_events(equipment_id,performed_at DESC);
CREATE INDEX diagnostic_quality_control_runs_date_idx ON clinical.diagnostic_quality_control_runs(organization_id,facility_id,performed_at DESC);

ALTER TABLE clinical.diagnostic_inventory_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE clinical.diagnostic_inventory_lots ENABLE ROW LEVEL SECURITY;
ALTER TABLE clinical.diagnostic_inventory_movements ENABLE ROW LEVEL SECURITY;
ALTER TABLE clinical.diagnostic_equipment ENABLE ROW LEVEL SECURITY;
ALTER TABLE clinical.diagnostic_equipment_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE clinical.diagnostic_quality_control_runs ENABLE ROW LEVEL SECURITY;

CREATE POLICY diagnostic_inventory_items_read ON clinical.diagnostic_inventory_items FOR SELECT TO authenticated USING(core.has_org_permission(organization_id,'diagnostics.orders.read') AND (core.has_org_permission(organization_id,'clinical.scope.override') OR core.has_facility_department_access(organization_id,facility_id,department_id)));
CREATE POLICY diagnostic_inventory_items_manage ON clinical.diagnostic_inventory_items FOR ALL TO authenticated USING(core.has_org_permission(organization_id,'diagnostics.catalog.manage') AND (core.has_org_permission(organization_id,'clinical.scope.override') OR core.has_facility_department_access(organization_id,facility_id,department_id))) WITH CHECK(core.has_org_permission(organization_id,'diagnostics.catalog.manage') AND (core.has_org_permission(organization_id,'clinical.scope.override') OR core.has_facility_department_access(organization_id,facility_id,department_id)));
CREATE POLICY diagnostic_inventory_lots_read ON clinical.diagnostic_inventory_lots FOR SELECT TO authenticated USING(core.has_org_permission(organization_id,'diagnostics.orders.read') AND (core.has_org_permission(organization_id,'clinical.scope.override') OR core.has_facility_department_access(organization_id,facility_id,NULL)));
CREATE POLICY diagnostic_inventory_lots_manage ON clinical.diagnostic_inventory_lots FOR INSERT TO authenticated WITH CHECK(core.has_org_permission(organization_id,'diagnostics.catalog.manage') AND (core.has_org_permission(organization_id,'clinical.scope.override') OR core.has_facility_department_access(organization_id,facility_id,NULL)));
CREATE POLICY diagnostic_inventory_lots_update ON clinical.diagnostic_inventory_lots FOR UPDATE TO authenticated USING(core.has_org_permission(organization_id,'diagnostics.catalog.manage') AND (core.has_org_permission(organization_id,'clinical.scope.override') OR core.has_facility_department_access(organization_id,facility_id,NULL))) WITH CHECK(core.has_org_permission(organization_id,'diagnostics.catalog.manage') AND (core.has_org_permission(organization_id,'clinical.scope.override') OR core.has_facility_department_access(organization_id,facility_id,NULL)));
CREATE POLICY diagnostic_inventory_movements_read ON clinical.diagnostic_inventory_movements FOR SELECT TO authenticated USING(core.has_org_permission(organization_id,'diagnostics.orders.read') AND (core.has_org_permission(organization_id,'clinical.scope.override') OR core.has_facility_department_access(organization_id,facility_id,NULL)));
CREATE POLICY diagnostic_inventory_movements_insert ON clinical.diagnostic_inventory_movements FOR INSERT TO authenticated WITH CHECK(core.has_org_permission(organization_id,'diagnostics.catalog.manage') AND actor_user_id=auth.uid() AND (core.has_org_permission(organization_id,'clinical.scope.override') OR core.has_facility_department_access(organization_id,facility_id,NULL)));
CREATE POLICY diagnostic_equipment_read ON clinical.diagnostic_equipment FOR SELECT TO authenticated USING(core.has_org_permission(organization_id,'diagnostics.orders.read') AND (core.has_org_permission(organization_id,'clinical.scope.override') OR core.has_facility_department_access(organization_id,facility_id,department_id)));
CREATE POLICY diagnostic_equipment_manage ON clinical.diagnostic_equipment FOR ALL TO authenticated USING(core.has_org_permission(organization_id,'diagnostics.catalog.manage') AND (core.has_org_permission(organization_id,'clinical.scope.override') OR core.has_facility_department_access(organization_id,facility_id,department_id))) WITH CHECK(core.has_org_permission(organization_id,'diagnostics.catalog.manage') AND (core.has_org_permission(organization_id,'clinical.scope.override') OR core.has_facility_department_access(organization_id,facility_id,department_id)));
CREATE POLICY diagnostic_equipment_events_read ON clinical.diagnostic_equipment_events FOR SELECT TO authenticated USING(core.has_org_permission(organization_id,'diagnostics.orders.read') AND (core.has_org_permission(organization_id,'clinical.scope.override') OR core.has_facility_department_access(organization_id,facility_id,NULL)));
CREATE POLICY diagnostic_equipment_events_insert ON clinical.diagnostic_equipment_events FOR INSERT TO authenticated WITH CHECK(core.has_org_permission(organization_id,'diagnostics.catalog.manage') AND actor_user_id=auth.uid() AND (core.has_org_permission(organization_id,'clinical.scope.override') OR core.has_facility_department_access(organization_id,facility_id,NULL)));
CREATE POLICY diagnostic_quality_control_read ON clinical.diagnostic_quality_control_runs FOR SELECT TO authenticated USING(core.has_org_permission(organization_id,'diagnostics.orders.read') AND (core.has_org_permission(organization_id,'clinical.scope.override') OR core.has_facility_department_access(organization_id,facility_id,NULL)));
CREATE POLICY diagnostic_quality_control_insert ON clinical.diagnostic_quality_control_runs FOR INSERT TO authenticated WITH CHECK(core.has_org_permission(organization_id,'diagnostics.catalog.manage') AND performed_by=auth.uid() AND (core.has_org_permission(organization_id,'clinical.scope.override') OR core.has_facility_department_access(organization_id,facility_id,NULL)));

GRANT SELECT,INSERT,UPDATE ON clinical.diagnostic_inventory_items TO authenticated;
GRANT SELECT,INSERT,UPDATE ON clinical.diagnostic_inventory_lots TO authenticated;
GRANT SELECT,INSERT ON clinical.diagnostic_inventory_movements TO authenticated;
GRANT SELECT,INSERT,UPDATE ON clinical.diagnostic_equipment TO authenticated;
GRANT SELECT,INSERT ON clinical.diagnostic_equipment_events TO authenticated;
GRANT SELECT,INSERT ON clinical.diagnostic_quality_control_runs TO authenticated;

CREATE OR REPLACE FUNCTION clinical.record_diagnostic_stock_movement(p_organization_id uuid,p_lot_id uuid,p_movement_type text,p_quantity numeric,p_note text DEFAULT NULL,p_reference_type text DEFAULT NULL,p_reference_id uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path TO 'pg_catalog','clinical','core'
AS $$
DECLARE v_lot clinical.diagnostic_inventory_lots%ROWTYPE; v_delta numeric; v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT core.has_org_permission(p_organization_id,'diagnostics.catalog.manage') THEN RAISE EXCEPTION 'Sem permissão para movimentar stock laboratorial.'; END IF;
 IF p_quantity IS NULL OR p_quantity<=0 THEN RAISE EXCEPTION 'A quantidade deve ser superior a zero.'; END IF;
 IF p_movement_type NOT IN ('receipt','consumption','adjustment_in','adjustment_out','waste','expired') THEN RAISE EXCEPTION 'Tipo de movimento inválido.'; END IF;
 SELECT * INTO v_lot FROM clinical.diagnostic_inventory_lots WHERE id=p_lot_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Lote não encontrado.'; END IF;
 IF NOT (core.has_org_permission(p_organization_id,'clinical.scope.override') OR core.has_facility_department_access(p_organization_id,v_lot.facility_id,NULL)) THEN RAISE EXCEPTION 'Sem acesso à unidade deste lote.'; END IF;
 IF v_lot.expiry_date IS NOT NULL AND v_lot.expiry_date<current_date AND p_movement_type NOT IN ('expired','waste') THEN RAISE EXCEPTION 'Lote expirado: apenas saída por expiração ou desperdício é permitida.'; END IF;
 IF v_lot.status='quarantined' AND p_movement_type NOT IN ('waste','expired') THEN RAISE EXCEPTION 'Lote em quarentena: movimento bloqueado.'; END IF;
 v_delta:=CASE WHEN p_movement_type IN ('receipt','adjustment_in') THEN p_quantity ELSE -p_quantity END;
 IF v_lot.quantity_available+v_delta<0 THEN RAISE EXCEPTION 'Stock insuficiente. Disponível: %',v_lot.quantity_available; END IF;
 UPDATE clinical.diagnostic_inventory_lots SET quantity_available=quantity_available+v_delta,status=CASE WHEN quantity_available+v_delta=0 THEN 'depleted' WHEN status='depleted' THEN 'active' ELSE status END,updated_at=now() WHERE id=p_lot_id;
 INSERT INTO clinical.diagnostic_inventory_movements(organization_id,facility_id,item_id,lot_id,movement_type,quantity,reference_type,reference_id,note,actor_user_id)
 VALUES(p_organization_id,v_lot.facility_id,v_lot.item_id,p_lot_id,p_movement_type,p_quantity,p_reference_type,p_reference_id,nullif(btrim(p_note),''),auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END; $$;
REVOKE ALL ON FUNCTION clinical.record_diagnostic_stock_movement(uuid,uuid,text,numeric,text,text,uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION clinical.record_diagnostic_stock_movement(uuid,uuid,text,numeric,text,text,uuid) TO authenticated;
CREATE OR REPLACE FUNCTION clinical.prevent_diagnostic_ledger_mutation() RETURNS trigger LANGUAGE plpgsql SET search_path TO 'pg_catalog'
AS $$ BEGIN RAISE EXCEPTION 'O histórico de movimentos e controlos é imutável; registe um movimento correctivo.'; END; $$;
CREATE TRIGGER diagnostic_inventory_movements_immutable BEFORE UPDATE OR DELETE ON clinical.diagnostic_inventory_movements FOR EACH ROW EXECUTE FUNCTION clinical.prevent_diagnostic_ledger_mutation();
CREATE TRIGGER diagnostic_equipment_events_immutable BEFORE UPDATE OR DELETE ON clinical.diagnostic_equipment_events FOR EACH ROW EXECUTE FUNCTION clinical.prevent_diagnostic_ledger_mutation();
CREATE TRIGGER diagnostic_quality_control_immutable BEFORE UPDATE OR DELETE ON clinical.diagnostic_quality_control_runs FOR EACH ROW EXECUTE FUNCTION clinical.prevent_diagnostic_ledger_mutation();