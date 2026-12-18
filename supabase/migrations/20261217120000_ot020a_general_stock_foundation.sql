-- OT-020A: Armazem Geral institucional. Migracao aditiva; nao cria stock inicial.
BEGIN;

INSERT INTO core.permissions(permission_code,domain,description) VALUES
 ('inventory.general.read','inventory','Consultar catalogo e stock do Armazem Geral.'),
 ('inventory.general.catalog.manage','inventory','Criar e actualizar artigos comuns do Armazem Geral.'),
 ('inventory.general.location.manage','inventory','Gerir armazens e localizacoes gerais.'),
 ('inventory.general.receipt.manage','inventory','Receber linhas de compras classificadas para stock geral.'),
 ('inventory.general.issue.manage','inventory','Preparar e confirmar saidas de stock geral.'),
 ('inventory.general.requisition.create','inventory','Criar requisicoes internas de materiais gerais.'),
 ('inventory.general.requisition.approve','inventory','Aprovar requisicoes internas de materiais gerais.')
ON CONFLICT (permission_code) DO NOTHING;

-- Seed least-privilege warehouse roles for existing and future institutions.
CREATE OR REPLACE FUNCTION core.seed_general_stock_role_permissions()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=''
AS $function$
DECLARE v_codes text[];
BEGIN
 IF NEW.role_key='warehouse_manager' THEN
  v_codes:=ARRAY[
   'inventory.general.read','inventory.general.catalog.manage','inventory.general.location.manage',
   'inventory.general.receipt.manage','inventory.general.issue.manage',
   'inventory.general.requisition.create','inventory.general.requisition.approve',
   'inventory.general.transfer.manage','inventory.general.count.manage','inventory.general.count.approve','inventory.general.quarantine.manage','inventory.general.return.manage',
   'procurement.read','procurement.receipt.manage'
  ];
 ELSIF NEW.role_key='warehouse_operator' THEN
  v_codes:=ARRAY[
   'inventory.general.read','inventory.general.receipt.manage','inventory.general.issue.manage',
   'procurement.read','procurement.receipt.manage'
  ];
 ELSIF NEW.role_key='department_manager' THEN
  v_codes:=ARRAY['inventory.general.read','inventory.general.requisition.create'];
 ELSIF NEW.role_key IN ('group_owner','institution_admin','hospital_admin') THEN
  v_codes:=ARRAY[
   'inventory.general.read','inventory.general.catalog.manage','inventory.general.location.manage',
   'inventory.general.receipt.manage','inventory.general.issue.manage',
   'inventory.general.requisition.create','inventory.general.requisition.approve',
   'inventory.general.transfer.manage','inventory.general.count.manage','inventory.general.count.approve','inventory.general.quarantine.manage','inventory.general.return.manage',
   'procurement.read','procurement.receipt.manage'
  ];
 ELSE
  RETURN NEW;
 END IF;
 INSERT INTO core.role_permissions(role_id,permission_id)
 SELECT NEW.id,p.id FROM core.permissions p
 WHERE p.permission_code=ANY(v_codes)
 ON CONFLICT(role_id,permission_id) DO NOTHING;
 RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION core.seed_general_stock_role_permissions() FROM public,anon,authenticated;

DROP TRIGGER IF EXISTS seed_general_stock_role_permissions ON core.roles;
CREATE TRIGGER seed_general_stock_role_permissions
AFTER INSERT OR UPDATE OF role_key ON core.roles
FOR EACH ROW EXECUTE FUNCTION core.seed_general_stock_role_permissions();

CREATE OR REPLACE FUNCTION core.seed_general_stock_roles_on_org_create()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=''
AS $function$
BEGIN
 INSERT INTO core.roles(organization_id,role_key,display_name,description,is_system,status)
 VALUES
  (NEW.id,'warehouse_manager','Gestor de Armazém','Gestão de catálogo, localizações, recepções, saídas, requisições, transferências e inventário.',true,'active'),
  (NEW.id,'warehouse_operator','Operador de Armazém','Recepção e movimentação operacional de stock dentro das unidades atribuídas.',true,'active')
 ON CONFLICT(organization_id,role_key) DO NOTHING;
 RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION core.seed_general_stock_roles_on_org_create() FROM public,anon,authenticated;

DROP TRIGGER IF EXISTS seed_general_stock_roles_on_org_create ON core.organizations;
CREATE TRIGGER seed_general_stock_roles_on_org_create
AFTER INSERT ON core.organizations
FOR EACH ROW EXECUTE FUNCTION core.seed_general_stock_roles_on_org_create();

-- Create the two system roles for every institution already registered.
INSERT INTO core.roles(organization_id,role_key,display_name,description,is_system,status)
SELECT o.id,'warehouse_manager','Gestor de Armazém',
 'Gestão de catálogo, localizações, recepções, saídas, requisições, transferências e inventário.',true,'active'
FROM core.organizations o
ON CONFLICT(organization_id,role_key) DO NOTHING;

INSERT INTO core.roles(organization_id,role_key,display_name,description,is_system,status)
SELECT o.id,'warehouse_operator','Operador de Armazém',
 'Recepção e movimentação operacional de stock dentro das unidades atribuídas.',true,'active'
FROM core.organizations o
ON CONFLICT(organization_id,role_key) DO NOTHING;

-- Backfill permission mappings for roles that existed before the trigger was installed.
INSERT INTO core.role_permissions(role_id,permission_id)
SELECT r.id,p.id
FROM core.roles r
JOIN core.permissions p ON p.permission_code=ANY(
 CASE
  WHEN r.role_key='warehouse_manager' THEN ARRAY[
   'inventory.general.read','inventory.general.catalog.manage','inventory.general.location.manage',
   'inventory.general.receipt.manage','inventory.general.issue.manage',
   'inventory.general.requisition.create','inventory.general.requisition.approve',
   'inventory.general.transfer.manage','inventory.general.count.manage','inventory.general.count.approve','inventory.general.quarantine.manage','inventory.general.return.manage',
   'procurement.read','procurement.receipt.manage'
  ]
  WHEN r.role_key='warehouse_operator' THEN ARRAY[
   'inventory.general.read','inventory.general.receipt.manage','inventory.general.issue.manage',
   'procurement.read','procurement.receipt.manage'
  ]
  WHEN r.role_key='department_manager' THEN ARRAY['inventory.general.read','inventory.general.requisition.create']
  WHEN r.role_key IN ('group_owner','institution_admin','hospital_admin') THEN ARRAY[
   'inventory.general.read','inventory.general.catalog.manage','inventory.general.location.manage',
   'inventory.general.receipt.manage','inventory.general.issue.manage',
   'inventory.general.requisition.create','inventory.general.requisition.approve',
   'inventory.general.transfer.manage','inventory.general.count.manage','inventory.general.count.approve','inventory.general.quarantine.manage','inventory.general.return.manage',
   'procurement.read','procurement.receipt.manage'
  ]
  ELSE ARRAY[]::text[]
 END
)
ON CONFLICT(role_id,permission_id) DO NOTHING;

-- Warehouse roles are facility-scoped through core.user_facilities.
CREATE OR REPLACE FUNCTION core.has_facility_department_access(
 p_organization_id uuid,p_facility_id uuid,p_department_id uuid
) RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'pg_catalog','core'
AS $function$
 SELECT EXISTS(
  SELECT 1
  FROM core.organization_memberships m
  JOIN core.roles r ON r.id=m.role_id AND r.organization_id=m.organization_id
  WHERE m.organization_id=p_organization_id
    AND m.user_id=auth.uid()
    AND m.membership_status='active'
    AND r.status='active'
    AND (
     r.role_key IN ('group_owner','institution_admin')
     OR (
      r.role_key IN ('maintenance_technician','it_support_agent','warehouse_manager','warehouse_operator')
      AND EXISTS(
       SELECT 1 FROM core.user_facilities uf
       WHERE uf.organization_id=p_organization_id
         AND uf.user_id=auth.uid()
         AND uf.facility_id=p_facility_id
      )
     )
     OR (
      EXISTS(
       SELECT 1 FROM core.user_facilities uf
       WHERE uf.organization_id=p_organization_id
         AND uf.user_id=auth.uid()
         AND uf.facility_id=p_facility_id
      )
      AND EXISTS(
       SELECT 1 FROM core.user_departments ud
       WHERE ud.organization_id=p_organization_id
         AND ud.user_id=auth.uid()
         AND ud.department_id=p_department_id
      )
     )
    )
 );
$function$;

CREATE TABLE IF NOT EXISTS hospital.general_stock_categories (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
 category_code text NOT NULL,
 category_name text NOT NULL CHECK(length(trim(category_name)) BETWEEN 2 AND 120),
 parent_category_id uuid,
 is_active boolean NOT NULL DEFAULT true,
 created_at timestamptz NOT NULL DEFAULT now(),
 CONSTRAINT general_stock_categories_org_code_uk UNIQUE(organization_id,category_code),
 CONSTRAINT general_stock_categories_id_org_uk UNIQUE(id,organization_id),
 CONSTRAINT general_stock_categories_parent_fk FOREIGN KEY(parent_category_id,organization_id)
  REFERENCES hospital.general_stock_categories(id,organization_id) ON DELETE RESTRICT
);

CREATE TABLE IF NOT EXISTS hospital.general_stock_items (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
 category_id uuid NOT NULL,
 sku text NOT NULL,
 barcode text,
 item_name text NOT NULL CHECK(length(trim(item_name)) BETWEEN 2 AND 200),
 description text,
 manufacturer text,
 unit_of_measure text NOT NULL DEFAULT 'un',
 item_type text NOT NULL DEFAULT 'consumable' CHECK(item_type IN ('consumable','office','it_consumable','cleaning','linen','maintenance_part','other')),
 tracks_lot boolean NOT NULL DEFAULT false,
 tracks_expiry boolean NOT NULL DEFAULT false,
 minimum_stock numeric(18,3) NOT NULL DEFAULT 0 CHECK(minimum_stock>=0),
 reorder_quantity numeric(18,3) NOT NULL DEFAULT 0 CHECK(reorder_quantity>=0),
 is_active boolean NOT NULL DEFAULT true,
 created_by uuid NOT NULL DEFAULT auth.uid(),
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 CONSTRAINT general_stock_items_org_sku_uk UNIQUE(organization_id,sku),
 CONSTRAINT general_stock_items_id_org_uk UNIQUE(id,organization_id),
 CONSTRAINT general_stock_items_category_fk FOREIGN KEY(category_id,organization_id)
  REFERENCES hospital.general_stock_categories(id,organization_id) ON DELETE RESTRICT
);
CREATE UNIQUE INDEX IF NOT EXISTS general_stock_items_org_barcode_uk
 ON hospital.general_stock_items(organization_id,barcode) WHERE barcode IS NOT NULL AND length(trim(barcode))>0;

CREATE TABLE IF NOT EXISTS hospital.general_stock_locations (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
 facility_id uuid NOT NULL,
 department_id uuid,
 location_code text NOT NULL,
 location_name text NOT NULL CHECK(length(trim(location_name)) BETWEEN 2 AND 160),
 location_type text NOT NULL DEFAULT 'central' CHECK(location_type IN ('central','unit','department','quarantine')),
 parent_location_id uuid,
 responsible_user_id uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
 is_active boolean NOT NULL DEFAULT true,
 created_at timestamptz NOT NULL DEFAULT now(),
 CONSTRAINT general_stock_locations_org_code_uk UNIQUE(organization_id,location_code),
 CONSTRAINT general_stock_locations_id_org_facility_uk UNIQUE(id,organization_id,facility_id),
 CONSTRAINT general_stock_locations_facility_fk FOREIGN KEY(facility_id,organization_id)
  REFERENCES core.facilities(id,organization_id) ON DELETE RESTRICT,
 CONSTRAINT general_stock_locations_department_fk FOREIGN KEY(department_id,facility_id,organization_id)
  REFERENCES core.departments(id,facility_id,organization_id) ON DELETE RESTRICT,
 CONSTRAINT general_stock_locations_parent_fk FOREIGN KEY(parent_location_id,organization_id,facility_id)
  REFERENCES hospital.general_stock_locations(id,organization_id,facility_id) ON DELETE RESTRICT
);

CREATE TABLE IF NOT EXISTS hospital.general_stock_lots (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL,
 facility_id uuid NOT NULL,
 item_id uuid NOT NULL,
 location_id uuid NOT NULL,
 lot_number text,
 expiry_date date,
 quantity_on_hand numeric(18,3) NOT NULL DEFAULT 0 CHECK(quantity_on_hand>=0),
 quantity_reserved numeric(18,3) NOT NULL DEFAULT 0 CHECK(quantity_reserved>=0 AND quantity_reserved<=quantity_on_hand),
 quantity_quarantine numeric(18,3) NOT NULL DEFAULT 0 CHECK(quantity_quarantine>=0 AND quantity_quarantine<=quantity_on_hand),
 unit_cost numeric(18,2) NOT NULL DEFAULT 0 CHECK(unit_cost>=0),
 currency_code char(3) NOT NULL DEFAULT 'AOA',
 status text NOT NULL DEFAULT 'available' CHECK(status IN ('available','quarantine','depleted','expired')),
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 CONSTRAINT general_stock_lots_item_fk FOREIGN KEY(item_id,organization_id)
  REFERENCES hospital.general_stock_items(id,organization_id) ON DELETE RESTRICT,
 CONSTRAINT general_stock_lots_location_fk FOREIGN KEY(location_id,organization_id,facility_id)
  REFERENCES hospital.general_stock_locations(id,organization_id,facility_id) ON DELETE RESTRICT,
 CONSTRAINT general_stock_lots_id_org_facility_uk UNIQUE(id,organization_id,facility_id)
);
CREATE INDEX IF NOT EXISTS general_stock_lots_org_location_item_idx
 ON hospital.general_stock_lots(organization_id,facility_id,location_id,item_id,status);
CREATE INDEX IF NOT EXISTS general_stock_lots_expiry_idx
 ON hospital.general_stock_lots(organization_id,expiry_date) WHERE expiry_date IS NOT NULL;

CREATE TABLE IF NOT EXISTS hospital.general_stock_movements (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL,
 facility_id uuid NOT NULL,
 item_id uuid NOT NULL,
 lot_id uuid,
 location_id uuid,
 movement_type text NOT NULL CHECK(movement_type IN ('receipt','issue','return','transfer_in','transfer_out','adjustment_in','adjustment_out','quarantine','release_quarantine')),
 quantity_delta numeric(18,3) NOT NULL CHECK(quantity_delta<>0),
 unit_cost numeric(18,2) NOT NULL DEFAULT 0 CHECK(unit_cost>=0),
 source_type text,
 source_id uuid,
 source_line_id uuid,
 idempotency_key text,
 reason text,
 actor_user_id uuid NOT NULL DEFAULT auth.uid(),
 occurred_at timestamptz NOT NULL DEFAULT now(),
 CONSTRAINT general_stock_movements_item_fk FOREIGN KEY(item_id,organization_id)
  REFERENCES hospital.general_stock_items(id,organization_id) ON DELETE RESTRICT,
 CONSTRAINT general_stock_movements_lot_fk FOREIGN KEY(lot_id,organization_id,facility_id)
  REFERENCES hospital.general_stock_lots(id,organization_id,facility_id) ON DELETE RESTRICT,
 CONSTRAINT general_stock_movements_location_fk FOREIGN KEY(location_id,organization_id,facility_id)
  REFERENCES hospital.general_stock_locations(id,organization_id,facility_id) ON DELETE RESTRICT
);
CREATE UNIQUE INDEX IF NOT EXISTS general_stock_movements_idempotency_uk
 ON hospital.general_stock_movements(organization_id,idempotency_key) WHERE idempotency_key IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS general_stock_movements_receipt_line_uk
 ON hospital.general_stock_movements(organization_id,source_line_id)
 WHERE source_type='procurement_receipt_item' AND source_line_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS general_stock_movements_item_date_idx
 ON hospital.general_stock_movements(organization_id,item_id,occurred_at DESC);

CREATE TABLE IF NOT EXISTS hospital.general_stock_requisitions (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL,
 facility_id uuid NOT NULL,
 department_id uuid NOT NULL,
 request_number text NOT NULL,
 requested_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 status text NOT NULL DEFAULT 'draft' CHECK(status IN ('draft','submitted','approved','partially_fulfilled','fulfilled','rejected','cancelled')),
 priority text NOT NULL DEFAULT 'normal' CHECK(priority IN ('low','normal','high','critical')),
 purpose text NOT NULL CHECK(length(trim(purpose))>=3),
 requested_for date,
 approved_by uuid REFERENCES auth.users(id),
 approved_at timestamptz,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 CONSTRAINT general_stock_requisitions_org_number_uk UNIQUE(organization_id,request_number),
 CONSTRAINT general_stock_requisitions_id_org_facility_uk UNIQUE(id,organization_id,facility_id),
 CONSTRAINT general_stock_requisitions_facility_fk FOREIGN KEY(facility_id,organization_id)
  REFERENCES core.facilities(id,organization_id) ON DELETE RESTRICT,
 CONSTRAINT general_stock_requisitions_department_fk FOREIGN KEY(department_id,facility_id,organization_id)
  REFERENCES core.departments(id,facility_id,organization_id) ON DELETE RESTRICT
);

CREATE TABLE IF NOT EXISTS hospital.general_stock_requisition_items (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL,
 facility_id uuid NOT NULL,
 requisition_id uuid NOT NULL,
 item_id uuid NOT NULL,
 quantity_requested numeric(18,3) NOT NULL CHECK(quantity_requested>0),
 quantity_approved numeric(18,3) NOT NULL DEFAULT 0 CHECK(quantity_approved>=0),
 quantity_fulfilled numeric(18,3) NOT NULL DEFAULT 0 CHECK(quantity_fulfilled>=0 AND quantity_fulfilled<=quantity_approved),
 unit_of_measure text NOT NULL,
 notes text,
 created_at timestamptz NOT NULL DEFAULT now(),
 CONSTRAINT general_stock_requisition_items_req_fk FOREIGN KEY(requisition_id,organization_id,facility_id)
  REFERENCES hospital.general_stock_requisitions(id,organization_id,facility_id) ON DELETE RESTRICT,
 CONSTRAINT general_stock_requisition_items_item_fk FOREIGN KEY(item_id,organization_id)
  REFERENCES hospital.general_stock_items(id,organization_id) ON DELETE RESTRICT
);

ALTER TABLE hospital.procurement_order_items
 ADD COLUMN IF NOT EXISTS destination_domain text NOT NULL DEFAULT 'service',
 ADD COLUMN IF NOT EXISTS general_stock_item_id uuid,
 ADD COLUMN IF NOT EXISTS general_stock_location_id uuid;
ALTER TABLE hospital.procurement_order_items
 ADD CONSTRAINT procurement_order_items_destination_domain_ck
 CHECK(destination_domain IN ('general_stock','pharmacy','diagnostics','asset','service'));
ALTER TABLE hospital.procurement_order_items
 ADD CONSTRAINT procurement_order_items_general_stock_item_fk
 FOREIGN KEY(general_stock_item_id,organization_id)
 REFERENCES hospital.general_stock_items(id,organization_id) ON DELETE RESTRICT;
ALTER TABLE hospital.procurement_order_items
 ADD CONSTRAINT procurement_order_items_general_stock_location_fk
 FOREIGN KEY(general_stock_location_id,organization_id,facility_id)
 REFERENCES hospital.general_stock_locations(id,organization_id,facility_id) ON DELETE RESTRICT;

CREATE OR REPLACE FUNCTION public.api_general_stock_classify_procurement_order_item(
 p_organization_id uuid,p_order_item_id uuid,p_destination_domain text,
 p_general_stock_item_id uuid DEFAULT NULL,p_general_stock_location_id uuid DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,hospital,core AS $$
DECLARE
 oi hospital.procurement_order_items%rowtype;
 o hospital.procurement_orders%rowtype;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTHENTICATION_REQUIRED' USING errcode='28000'; END IF;
 IF NOT core.password_rotation_access_allowed() THEN RAISE EXCEPTION 'PASSWORD_UPDATE_REQUIRED' USING errcode='42501'; END IF;
 IF NOT core.has_org_permission(p_organization_id,'inventory.general.catalog.manage') THEN
  RAISE EXCEPTION 'Sem permissao para classificar linhas do Armazem Geral.' USING errcode='42501';
 END IF;
 IF p_destination_domain IS DISTINCT FROM 'general_stock' THEN
  RAISE EXCEPTION 'Este fluxo só permite classificar para Armazém Geral; Farmácia, Diagnóstico, Património e Serviços aguardam adaptadores próprios.' USING errcode='22023';
 END IF;
 SELECT * INTO oi FROM hospital.procurement_order_items
 WHERE id=p_order_item_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Linha de encomenda nao encontrada.' USING errcode='P0002'; END IF;
 SELECT * INTO o FROM hospital.procurement_orders
 WHERE id=oi.order_id AND organization_id=p_organization_id;
 IF NOT FOUND OR o.status<>'issued' OR oi.quantity_received>0 THEN
  RAISE EXCEPTION 'Só é possível classificar linhas de encomendas emitidas e ainda não recebidas.' USING errcode='55000';
 END IF;
 IF NOT core.has_facility_department_access(
  p_organization_id,o.facility_id,
  (select r.department_id from hospital.procurement_requisitions r
   where r.id=o.requisition_id and r.organization_id=p_organization_id)
 ) THEN RAISE EXCEPTION 'Sem acesso à unidade/departamento da encomenda.' USING errcode='42501'; END IF;
 IF p_general_stock_item_id IS NULL OR NOT EXISTS(
  SELECT 1 FROM hospital.general_stock_items
  WHERE id=p_general_stock_item_id AND organization_id=p_organization_id AND is_active
 ) THEN
  RAISE EXCEPTION 'Seleccione um artigo activo do Armazém Geral.' USING errcode='22023';
 END IF;
 IF p_general_stock_location_id IS NOT NULL AND NOT EXISTS(
  SELECT 1 FROM hospital.general_stock_locations
  WHERE id=p_general_stock_location_id AND organization_id=p_organization_id
    AND facility_id=o.facility_id AND is_active
    AND core.has_facility_department_access(p_organization_id,facility_id,department_id)
 ) THEN
  RAISE EXCEPTION 'Local de stock inválido ou sem acesso.' USING errcode='23503';
 END IF;
 UPDATE hospital.procurement_order_items
 SET destination_domain='general_stock',
     general_stock_item_id=p_general_stock_item_id,
     general_stock_location_id=p_general_stock_location_id
 WHERE id=oi.id AND organization_id=p_organization_id;
 RETURN jsonb_build_object('order_item_id',oi.id,'destination_domain','general_stock');
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_classify_procurement_order_item(uuid,uuid,text,uuid,uuid) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_classify_procurement_order_item(uuid,uuid,text,uuid,uuid) TO authenticated;

ALTER TABLE hospital.general_stock_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE hospital.general_stock_categories FORCE ROW LEVEL SECURITY;
ALTER TABLE hospital.general_stock_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE hospital.general_stock_items FORCE ROW LEVEL SECURITY;
ALTER TABLE hospital.general_stock_locations ENABLE ROW LEVEL SECURITY;
ALTER TABLE hospital.general_stock_locations FORCE ROW LEVEL SECURITY;
ALTER TABLE hospital.general_stock_lots ENABLE ROW LEVEL SECURITY;
ALTER TABLE hospital.general_stock_lots FORCE ROW LEVEL SECURITY;
ALTER TABLE hospital.general_stock_movements ENABLE ROW LEVEL SECURITY;
ALTER TABLE hospital.general_stock_movements FORCE ROW LEVEL SECURITY;
ALTER TABLE hospital.general_stock_requisitions ENABLE ROW LEVEL SECURITY;
ALTER TABLE hospital.general_stock_requisitions FORCE ROW LEVEL SECURITY;
ALTER TABLE hospital.general_stock_requisition_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE hospital.general_stock_requisition_items FORCE ROW LEVEL SECURITY;

CREATE POLICY general_stock_categories_read ON hospital.general_stock_categories FOR SELECT TO authenticated
 USING(core.has_org_permission(organization_id,'inventory.general.read') OR core.has_org_permission(organization_id,'inventory.general.catalog.manage'));
CREATE POLICY general_stock_categories_manage ON hospital.general_stock_categories FOR ALL TO authenticated
 USING(core.has_org_permission(organization_id,'inventory.general.catalog.manage'))
 WITH CHECK(core.has_org_permission(organization_id,'inventory.general.catalog.manage'));

CREATE POLICY general_stock_items_read ON hospital.general_stock_items FOR SELECT TO authenticated
 USING(core.has_org_permission(organization_id,'inventory.general.read') OR core.has_org_permission(organization_id,'inventory.general.catalog.manage'));
CREATE POLICY general_stock_items_manage ON hospital.general_stock_items FOR ALL TO authenticated
 USING(core.has_org_permission(organization_id,'inventory.general.catalog.manage'))
 WITH CHECK(core.has_org_permission(organization_id,'inventory.general.catalog.manage'));

CREATE POLICY general_stock_locations_read ON hospital.general_stock_locations FOR SELECT TO authenticated
 USING(core.has_org_permission(organization_id,'inventory.general.read') OR core.has_org_permission(organization_id,'inventory.general.location.manage'));
CREATE POLICY general_stock_locations_manage ON hospital.general_stock_locations FOR ALL TO authenticated
 USING(core.has_org_permission(organization_id,'inventory.general.location.manage') AND core.has_facility_department_access(organization_id,facility_id,department_id))
 WITH CHECK(core.has_org_permission(organization_id,'inventory.general.location.manage') AND core.has_facility_department_access(organization_id,facility_id,department_id));

CREATE POLICY general_stock_lots_read ON hospital.general_stock_lots FOR SELECT TO authenticated
 USING(core.has_org_permission(organization_id,'inventory.general.read') OR core.has_org_permission(organization_id,'inventory.general.receipt.manage') OR core.has_org_permission(organization_id,'inventory.general.issue.manage'));
CREATE POLICY general_stock_movements_read ON hospital.general_stock_movements FOR SELECT TO authenticated
 USING(core.has_org_permission(organization_id,'inventory.general.read'));

CREATE POLICY general_stock_requisitions_read ON hospital.general_stock_requisitions FOR SELECT TO authenticated
 USING(core.has_org_permission(organization_id,'inventory.general.read') OR core.has_org_permission(organization_id,'inventory.general.requisition.approve') OR (requested_by=auth.uid() AND core.has_org_permission(organization_id,'inventory.general.requisition.create')));
CREATE POLICY general_stock_requisitions_insert ON hospital.general_stock_requisitions FOR INSERT TO authenticated
 WITH CHECK(requested_by=auth.uid() AND core.has_org_permission(organization_id,'inventory.general.requisition.create') AND core.has_facility_department_access(organization_id,facility_id,department_id));
CREATE POLICY general_stock_requisitions_update ON hospital.general_stock_requisitions FOR UPDATE TO authenticated
 USING(core.has_org_permission(organization_id,'inventory.general.requisition.approve') OR (requested_by=auth.uid() AND status='draft' AND core.has_org_permission(organization_id,'inventory.general.requisition.create')))
 WITH CHECK(core.has_org_permission(organization_id,'inventory.general.requisition.approve') OR (requested_by=auth.uid() AND status IN ('draft','submitted') AND core.has_org_permission(organization_id,'inventory.general.requisition.create')));
CREATE POLICY general_stock_requisition_items_read ON hospital.general_stock_requisition_items FOR SELECT TO authenticated
 USING(core.has_org_permission(organization_id,'inventory.general.read') OR core.has_org_permission(organization_id,'inventory.general.requisition.approve') OR core.has_org_permission(organization_id,'inventory.general.requisition.create'));
CREATE POLICY general_stock_requisition_items_manage ON hospital.general_stock_requisition_items FOR ALL TO authenticated
 USING(core.has_org_permission(organization_id,'inventory.general.requisition.create') OR core.has_org_permission(organization_id,'inventory.general.requisition.approve'))
 WITH CHECK(core.has_org_permission(organization_id,'inventory.general.requisition.create') OR core.has_org_permission(organization_id,'inventory.general.requisition.approve'));

REVOKE ALL ON hospital.general_stock_categories,hospital.general_stock_items,hospital.general_stock_locations,hospital.general_stock_lots,hospital.general_stock_movements,hospital.general_stock_requisitions,hospital.general_stock_requisition_items FROM anon;
GRANT SELECT,INSERT,UPDATE ON hospital.general_stock_categories,hospital.general_stock_items,hospital.general_stock_locations TO authenticated;
GRANT SELECT ON hospital.general_stock_lots,hospital.general_stock_movements TO authenticated;
GRANT SELECT,INSERT,UPDATE ON hospital.general_stock_requisitions,hospital.general_stock_requisition_items TO authenticated;
REVOKE INSERT,UPDATE,DELETE ON hospital.general_stock_lots,hospital.general_stock_movements FROM authenticated;

CREATE OR REPLACE FUNCTION public.api_general_stock_create_item(
 p_organization_id uuid,p_category_id uuid,p_sku text,p_item_name text,p_unit_of_measure text,
 p_item_type text DEFAULT 'consumable',p_barcode text DEFAULT NULL,p_description text DEFAULT NULL,
 p_manufacturer text DEFAULT NULL,p_tracks_lot boolean DEFAULT false,p_tracks_expiry boolean DEFAULT false,
 p_minimum_stock numeric DEFAULT 0,p_reorder_quantity numeric DEFAULT 0
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,public,hospital,core AS $$
DECLARE v hospital.general_stock_items%rowtype;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTHENTICATION_REQUIRED' USING errcode='28000'; END IF;
 IF NOT core.password_rotation_access_allowed() THEN RAISE EXCEPTION 'PASSWORD_UPDATE_REQUIRED' USING errcode='42501'; END IF;
 IF auth.uid() IS NULL OR NOT core.has_org_permission(p_organization_id,'inventory.general.catalog.manage') THEN RAISE EXCEPTION 'Sem permissao para gerir o catalogo.' USING errcode='42501'; END IF;
 IF nullif(trim(p_sku),'') IS NULL OR nullif(trim(p_item_name),'') IS NULL OR nullif(trim(p_unit_of_measure),'') IS NULL THEN RAISE EXCEPTION 'SKU, designacao e unidade sao obrigatorios.' USING errcode='22023'; END IF;
 IF p_tracks_expiry AND NOT p_tracks_lot THEN RAISE EXCEPTION 'O controlo de validade exige controlo de lote.' USING errcode='22023'; END IF;
 IF p_item_type NOT IN ('consumable','office','it_consumable','cleaning','linen','maintenance_part','other') THEN RAISE EXCEPTION 'Tipo de artigo invalido.' USING errcode='22023'; END IF;
 INSERT INTO hospital.general_stock_items(organization_id,category_id,sku,barcode,item_name,description,manufacturer,unit_of_measure,item_type,tracks_lot,tracks_expiry,minimum_stock,reorder_quantity,created_by)
 VALUES(p_organization_id,p_category_id,trim(p_sku),nullif(trim(p_barcode),''),trim(p_item_name),p_description,p_manufacturer,trim(p_unit_of_measure),p_item_type,p_tracks_lot,p_tracks_expiry,greatest(coalesce(p_minimum_stock,0),0),greatest(coalesce(p_reorder_quantity,0),0),auth.uid())
 RETURNING * INTO v;
 RETURN jsonb_build_object('id',v.id,'sku',v.sku,'item_name',v.item_name);
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_create_item(uuid,uuid,text,text,text,text,text,text,text,boolean,boolean,numeric,numeric) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_create_item(uuid,uuid,text,text,text,text,text,text,text,boolean,boolean,numeric,numeric) TO authenticated;

CREATE OR REPLACE FUNCTION public.api_general_stock_create_location(
 p_organization_id uuid,p_facility_id uuid,p_location_code text,p_location_name text,
 p_location_type text DEFAULT 'central',p_department_id uuid DEFAULT NULL,p_parent_location_id uuid DEFAULT NULL,
 p_responsible_user_id uuid DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,public,hospital,core AS $$
DECLARE v hospital.general_stock_locations%rowtype;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTHENTICATION_REQUIRED' USING errcode='28000'; END IF;
 IF NOT core.password_rotation_access_allowed() THEN RAISE EXCEPTION 'PASSWORD_UPDATE_REQUIRED' USING errcode='42501'; END IF;
 IF auth.uid() IS NULL OR NOT core.has_org_permission(p_organization_id,'inventory.general.location.manage') THEN RAISE EXCEPTION 'Sem permissao para gerir armazens.' USING errcode='42501'; END IF;
 IF NOT core.has_facility_department_access(p_organization_id,p_facility_id,p_department_id) THEN RAISE EXCEPTION 'Sem acesso a unidade/departamento.' USING errcode='42501'; END IF;
 IF p_location_type NOT IN ('central','unit','department','quarantine') OR nullif(trim(p_location_code),'') IS NULL OR nullif(trim(p_location_name),'') IS NULL THEN RAISE EXCEPTION 'Dados da localizacao invalidos.' USING errcode='22023'; END IF;
 INSERT INTO hospital.general_stock_locations(organization_id,facility_id,department_id,location_code,location_name,location_type,parent_location_id,responsible_user_id)
 VALUES(p_organization_id,p_facility_id,p_department_id,trim(p_location_code),trim(p_location_name),p_location_type,p_parent_location_id,p_responsible_user_id)
 RETURNING * INTO v;
 RETURN jsonb_build_object('id',v.id,'location_code',v.location_code,'location_name',v.location_name);
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_create_location(uuid,uuid,text,text,text,uuid,uuid,uuid) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_create_location(uuid,uuid,text,text,text,uuid,uuid,uuid) TO authenticated;

CREATE UNIQUE INDEX IF NOT EXISTS general_stock_procurement_receipt_line_uq
 ON hospital.general_stock_movements(organization_id,source_type,source_line_id)
 WHERE source_type='procurement_receipt' AND movement_type='receipt' AND source_line_id IS NOT NULL;

CREATE OR REPLACE FUNCTION public.api_general_stock_receive_procurement_receipt(
 p_organization_id uuid,p_receipt_item_id uuid,p_destination_location_id uuid,
 p_lot_number text DEFAULT NULL,p_expiry_date date DEFAULT NULL,p_unit_cost numeric DEFAULT 0,
 p_idempotency_key text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,hospital,core AS $$
DECLARE
 ri hospital.procurement_receipt_items%rowtype;
 r hospital.procurement_receipts%rowtype;
 o hospital.procurement_orders%rowtype;
 oi hospital.procurement_order_items%rowtype;
 l hospital.general_stock_locations%rowtype;
 lot hospital.general_stock_lots%rowtype;
 m hospital.general_stock_movements%rowtype;
 item_id uuid;
 lot_id uuid;
 qty numeric;
 v_tracks_lot boolean;
 v_tracks_expiry boolean;
 v_key text;
 v_cost numeric;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTHENTICATION_REQUIRED' USING errcode='28000'; END IF;
 IF NOT core.password_rotation_access_allowed() THEN RAISE EXCEPTION 'PASSWORD_UPDATE_REQUIRED' USING errcode='42501'; END IF;
 IF NOT core.has_org_permission(p_organization_id,'inventory.general.receipt.manage')
    OR NOT core.has_org_permission(p_organization_id,'procurement.receipt.manage') THEN
  RAISE EXCEPTION 'Sao necessarias permissoes de recepcao de compras e stock geral.' USING errcode='42501';
 END IF;
 SELECT * INTO ri FROM hospital.procurement_receipt_items
 WHERE id=p_receipt_item_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Linha de recepcao nao encontrada.' USING errcode='P0002'; END IF;
 SELECT * INTO r FROM hospital.procurement_receipts
 WHERE id=ri.receipt_id AND organization_id=p_organization_id;
 IF NOT FOUND OR r.status<>'confirmed' OR ri.condition<>'good' THEN
  RAISE EXCEPTION 'A linha tem de pertencer a uma recepcao confirmada e estar em boas condicoes.' USING errcode='55000';
 END IF;
 SELECT * INTO oi FROM hospital.procurement_order_items
 WHERE id=ri.order_item_id AND organization_id=p_organization_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Linha da encomenda nao encontrada.' USING errcode='23503'; END IF;
 SELECT * INTO o FROM hospital.procurement_orders
 WHERE id=oi.order_id AND organization_id=p_organization_id;
 IF NOT FOUND OR o.status NOT IN ('partially_received','received') THEN
  RAISE EXCEPTION 'Encomenda sem recepcao confirmada.' USING errcode='55000';
 END IF;
 IF NOT core.has_facility_department_access(
  p_organization_id,r.facility_id,
  (select pr.department_id from hospital.procurement_requisitions pr
   where pr.id=o.requisition_id and pr.organization_id=p_organization_id)
 ) THEN RAISE EXCEPTION 'Sem acesso à unidade/departamento da recepcao.' USING errcode='42501'; END IF;
 IF oi.destination_domain<>'general_stock' OR oi.general_stock_item_id IS NULL THEN
  RAISE EXCEPTION 'A linha da compra nao esta classificada para o Armazem Geral.' USING errcode='22023';
 END IF;
 item_id:=oi.general_stock_item_id;
 IF NOT EXISTS(SELECT 1 FROM hospital.general_stock_items WHERE id=item_id AND organization_id=p_organization_id AND is_active) THEN
  RAISE EXCEPTION 'Artigo do Armazem Geral inexistente ou inactivo.' USING errcode='22023';
 END IF;
 IF oi.general_stock_location_id IS NOT NULL AND oi.general_stock_location_id<>p_destination_location_id THEN
  RAISE EXCEPTION 'O local indicado difere do local aprovado na encomenda.' USING errcode='22023';
 END IF;
 SELECT * INTO l FROM hospital.general_stock_locations
 WHERE id=p_destination_location_id AND organization_id=p_organization_id
   AND facility_id=ri.facility_id AND is_active FOR UPDATE;
 IF NOT FOUND OR NOT core.has_facility_department_access(p_organization_id,l.facility_id,l.department_id) THEN
  RAISE EXCEPTION 'Armazem de destino invalido ou sem acesso.' USING errcode='42501';
 END IF;
 SELECT tracks_lot,tracks_expiry INTO v_tracks_lot,v_tracks_expiry
 FROM hospital.general_stock_items WHERE id=item_id AND organization_id=p_organization_id;
 IF v_tracks_lot AND nullif(trim(p_lot_number),'') IS NULL THEN
  RAISE EXCEPTION 'Numero de lote obrigatorio para este artigo.' USING errcode='22023';
 END IF;
 IF v_tracks_expiry AND p_expiry_date IS NULL THEN
  RAISE EXCEPTION 'Validade obrigatoria para este artigo.' USING errcode='22023';
 END IF;
 IF p_expiry_date IS NOT NULL AND p_expiry_date<current_date THEN
  RAISE EXCEPTION 'Nao e permitido receber um lote expirado.' USING errcode='22023';
 END IF;
 IF p_unit_cost IS NOT NULL AND p_unit_cost<0 THEN
  RAISE EXCEPTION 'Custo unitario nao pode ser negativo.' USING errcode='22023';
 END IF;
 v_key:=coalesce(nullif(trim(p_idempotency_key),''),'receipt:'||ri.id::text);
 IF v_key !~ '^[A-Za-z0-9._:-]{8,120}$' THEN
  RAISE EXCEPTION 'Chave de idempotencia invalida.' USING errcode='22023';
 END IF;
 v_cost:=greatest(coalesce(p_unit_cost,0),0);
 qty:=ri.quantity_received;

 SELECT * INTO m FROM hospital.general_stock_movements
 WHERE organization_id=p_organization_id AND source_type='procurement_receipt'
   AND source_id=r.id AND source_line_id=ri.id AND movement_type='receipt'
 FOR UPDATE;
 IF FOUND THEN
  SELECT * INTO lot FROM hospital.general_stock_lots
  WHERE id=m.lot_id AND organization_id=p_organization_id;
  IF NOT FOUND OR m.idempotency_key IS DISTINCT FROM v_key
     OR m.quantity_delta IS DISTINCT FROM qty
     OR m.location_id IS DISTINCT FROM p_destination_location_id
     OR lot.item_id IS DISTINCT FROM item_id
     OR lot.lot_number IS DISTINCT FROM nullif(trim(p_lot_number),'')
     OR lot.expiry_date IS DISTINCT FROM p_expiry_date
     OR lot.unit_cost IS DISTINCT FROM v_cost THEN
   RAISE EXCEPTION 'Esta linha de recepcao ja foi integrada com parametros diferentes.' USING errcode='22023';
  END IF;
  RETURN jsonb_build_object('lot_id',lot.id,'item_id',item_id,'quantity_received',qty,'status','already_processed');
 END IF;

 INSERT INTO hospital.general_stock_lots(
  organization_id,facility_id,item_id,location_id,lot_number,expiry_date,
  quantity_on_hand,unit_cost,currency_code,status
 ) VALUES(
  p_organization_id,ri.facility_id,item_id,l.id,nullif(trim(p_lot_number),''),
  p_expiry_date,qty,v_cost,o.currency_code,'available'
 ) RETURNING id INTO lot_id;

 INSERT INTO hospital.general_stock_movements(
  organization_id,facility_id,item_id,lot_id,location_id,movement_type,quantity_delta,
  unit_cost,source_type,source_id,source_line_id,idempotency_key,reason
 ) VALUES(
  p_organization_id,ri.facility_id,item_id,lot_id,l.id,'receipt',qty,v_cost,
  'procurement_receipt',r.id,ri.id,v_key,'Recepcao de compra confirmada.'
 );

 RETURN jsonb_build_object('lot_id',lot_id,'item_id',item_id,'quantity_received',qty,'status','received');
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_receive_procurement_receipt(uuid,uuid,uuid,text,date,numeric,text) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_receive_procurement_receipt(uuid,uuid,uuid,text,date,numeric,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.api_general_stock_issue(
 p_organization_id uuid,p_lot_id uuid,p_quantity numeric,p_reason text,
 p_requisition_item_id uuid DEFAULT NULL,p_idempotency_key text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,hospital,core AS $$
DECLARE l hospital.general_stock_lots%rowtype; m hospital.general_stock_movements%rowtype; ri hospital.general_stock_requisition_items%rowtype; rq hospital.general_stock_requisitions%rowtype;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTHENTICATION_REQUIRED' USING errcode='28000'; END IF;
 IF NOT core.password_rotation_access_allowed() THEN RAISE EXCEPTION 'PASSWORD_UPDATE_REQUIRED' USING errcode='42501'; END IF;
 IF auth.uid() IS NULL OR NOT core.has_org_permission(p_organization_id,'inventory.general.issue.manage') THEN RAISE EXCEPTION 'Sem permissao para saida de stock.' USING errcode='42501'; END IF;
 IF p_requisition_item_id IS NULL THEN RAISE EXCEPTION 'Toda a saida deve estar associada a uma requisicao aprovada.' USING errcode='22023'; END IF;
 IF p_quantity IS NULL OR p_quantity<=0 OR length(trim(coalesce(p_reason,'')))<3 THEN RAISE EXCEPTION 'Quantidade e motivo validos sao obrigatorios.' USING errcode='22023'; END IF;
 IF p_idempotency_key IS NOT NULL AND EXISTS(SELECT 1 FROM hospital.general_stock_movements WHERE organization_id=p_organization_id AND idempotency_key=p_idempotency_key) THEN
  SELECT * INTO m FROM hospital.general_stock_movements WHERE organization_id=p_organization_id AND idempotency_key=p_idempotency_key;
  RETURN jsonb_build_object('movement_id',m.id,'status','already_processed');
 END IF;
 SELECT * INTO l FROM hospital.general_stock_lots WHERE id=p_lot_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND OR l.status<>'available' OR l.quantity_on_hand-l.quantity_reserved-l.quantity_quarantine<p_quantity THEN RAISE EXCEPTION 'Lote indisponivel ou saldo insuficiente.' USING errcode='55000'; END IF;
 IF l.expiry_date IS NOT NULL AND l.expiry_date<current_date THEN RAISE EXCEPTION 'Lote expirado nao pode ser movimentado.' USING errcode='55000'; END IF;
 SELECT * INTO ri FROM hospital.general_stock_requisition_items WHERE id=p_requisition_item_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND OR ri.item_id<>l.item_id OR ri.facility_id<>l.facility_id OR ri.quantity_approved-ri.quantity_fulfilled<p_quantity THEN RAISE EXCEPTION 'Linha de requisicao invalida ou quantidade superior a aprovada.' USING errcode='55000'; END IF;
 SELECT * INTO rq FROM hospital.general_stock_requisitions WHERE id=ri.requisition_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND OR rq.status NOT IN ('approved','partially_fulfilled') OR NOT core.has_facility_department_access(p_organization_id,rq.facility_id,rq.department_id) THEN RAISE EXCEPTION 'A requisicao nao esta aprovada ou fora do ambito de acesso.' USING errcode='42501'; END IF;
 UPDATE hospital.general_stock_lots SET quantity_on_hand=quantity_on_hand-p_quantity,status=CASE WHEN quantity_on_hand-p_quantity=0 THEN 'depleted' ELSE status END,updated_at=now() WHERE id=l.id;
 UPDATE hospital.general_stock_requisition_items SET quantity_fulfilled=quantity_fulfilled+p_quantity WHERE id=ri.id;
 UPDATE hospital.general_stock_requisitions SET status=CASE WHEN NOT EXISTS(SELECT 1 FROM hospital.general_stock_requisition_items x WHERE x.requisition_id=rq.id AND x.organization_id=p_organization_id AND x.quantity_fulfilled<x.quantity_approved) THEN 'fulfilled' ELSE 'partially_fulfilled' END,updated_at=now() WHERE id=rq.id;
 INSERT INTO hospital.general_stock_movements(organization_id,facility_id,item_id,lot_id,location_id,movement_type,quantity_delta,unit_cost,source_type,source_id,source_line_id,idempotency_key,reason)
 VALUES(l.organization_id,l.facility_id,l.item_id,l.id,l.location_id,'issue',-p_quantity,l.unit_cost,'requisition',p_requisition_item_id,p_requisition_item_id,p_idempotency_key,trim(p_reason))
 RETURNING * INTO m;
 RETURN jsonb_build_object('movement_id',m.id,'lot_id',l.id,'quantity_issued',p_quantity,'status','issued');
END $$;
REVOKE ALL ON FUNCTION public.api_general_stock_issue(uuid,uuid,numeric,text,uuid,text) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.api_general_stock_issue(uuid,uuid,numeric,text,uuid,text) TO authenticated;

COMMIT;
