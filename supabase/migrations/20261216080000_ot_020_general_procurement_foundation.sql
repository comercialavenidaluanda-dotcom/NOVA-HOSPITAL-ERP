-- OT-020: general institutional procurement, reusing the existing supplier register.
BEGIN;

CREATE SEQUENCE IF NOT EXISTS hospital.procurement_requisition_seq;
CREATE SEQUENCE IF NOT EXISTS hospital.procurement_order_seq;
CREATE SEQUENCE IF NOT EXISTS hospital.procurement_receipt_seq;

ALTER TABLE pharmacy.suppliers
  ADD CONSTRAINT suppliers_id_organization_id_uk UNIQUE (id, organization_id);

INSERT INTO core.permissions(permission_code,domain,description) VALUES
 ('procurement.read','procurement','Consultar requisições, propostas, encomendas e recepções autorizadas.'),
 ('procurement.supplier.read','procurement','Consultar o cadastro institucional de fornecedores.'),
 ('procurement.supplier.manage','procurement','Criar e actualizar fornecedores institucionais.'),
 ('procurement.requisition.create','procurement','Criar e submeter requisições internas de materiais e serviços.'),
 ('procurement.requisition.manage','procurement','Analisar e gerir requisições de compra.'),
 ('procurement.requisition.approve','procurement','Aprovar ou rejeitar requisições de compra.'),
 ('procurement.quote.manage','procurement','Registar e comparar propostas de fornecedores.'),
 ('procurement.order.manage','procurement','Preparar e gerir encomendas gerais a fornecedores.'),
 ('procurement.order.approve','procurement','Aprovar e emitir encomendas gerais.'),
 ('procurement.receipt.manage','procurement','Registar e validar recepções de bens e serviços.')
ON CONFLICT (permission_code) DO NOTHING;

CREATE TABLE IF NOT EXISTS hospital.procurement_requisitions (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
 facility_id uuid NOT NULL,
 department_id uuid NOT NULL,
 request_code text NOT NULL DEFAULT ('REQ-'||to_char(now(),'YYYY')||'-'||lpad(nextval('hospital.procurement_requisition_seq')::text,6,'0')),
 requester_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 request_type text NOT NULL CHECK (request_type IN ('goods','service','asset','maintenance','other')),
 title text NOT NULL CHECK (length(trim(title))>=3),
 justification text NOT NULL CHECK (length(trim(justification))>=5),
 priority text NOT NULL DEFAULT 'normal' CHECK (priority IN ('low','normal','high','critical')),
 status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','submitted','under_review','approved','rejected','converted_to_order','cancelled')),
 needed_by date,
 currency_code char(3) NOT NULL DEFAULT 'AOA' CHECK (currency_code ~ '^[A-Z]{3}$'),
 estimated_total numeric(18,2) NOT NULL DEFAULT 0 CHECK (estimated_total>=0),
 cost_center text,
 notes text,
 submitted_at timestamptz,
 reviewed_by uuid REFERENCES auth.users(id),
 reviewed_at timestamptz,
 approved_by uuid REFERENCES auth.users(id),
 approved_at timestamptz,
 rejected_by uuid REFERENCES auth.users(id),
 rejected_at timestamptz,
 rejection_reason text,
 created_by uuid NOT NULL DEFAULT auth.uid(),
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 CONSTRAINT procurement_requisitions_org_code_uk UNIQUE (organization_id,request_code),
 CONSTRAINT procurement_requisitions_facility_fk FOREIGN KEY (facility_id,organization_id)
   REFERENCES core.facilities(id,organization_id) ON DELETE RESTRICT,
 CONSTRAINT procurement_requisitions_department_fk FOREIGN KEY (department_id,facility_id,organization_id)
   REFERENCES core.departments(id,facility_id,organization_id) ON DELETE RESTRICT
);

ALTER TABLE hospital.procurement_requisitions ADD CONSTRAINT procurement_requisitions_id_org_facility_uk UNIQUE(id,organization_id,facility_id);

CREATE TABLE IF NOT EXISTS hospital.procurement_requisition_items (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL,
 facility_id uuid NOT NULL,
 requisition_id uuid NOT NULL,
 line_number integer NOT NULL CHECK (line_number>0),
 item_description text NOT NULL CHECK (length(trim(item_description))>=2),
 item_category text NOT NULL DEFAULT 'general',
 specification text,
 quantity numeric(18,3) NOT NULL CHECK (quantity>0),
 unit_of_measure text NOT NULL DEFAULT 'un',
 estimated_unit_cost numeric(18,2) NOT NULL DEFAULT 0 CHECK (estimated_unit_cost>=0),
 estimated_line_total numeric(18,2) GENERATED ALWAYS AS (round(quantity*estimated_unit_cost,2)) STORED,
 created_at timestamptz NOT NULL DEFAULT now(),
 CONSTRAINT procurement_requisition_items_line_uk UNIQUE (requisition_id,line_number),
 CONSTRAINT procurement_requisition_items_tenant_fk FOREIGN KEY (requisition_id,organization_id,facility_id)
   REFERENCES hospital.procurement_requisitions(id,organization_id,facility_id) ON DELETE RESTRICT
);

ALTER TABLE hospital.procurement_requisition_items ADD CONSTRAINT procurement_requisition_items_id_org_facility_uk UNIQUE(id,organization_id,facility_id);

CREATE TABLE IF NOT EXISTS hospital.procurement_quotes (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL,
 facility_id uuid NOT NULL,
 requisition_id uuid NOT NULL,
 supplier_id uuid NOT NULL,
 quote_number text,
 quote_date date NOT NULL DEFAULT current_date,
 valid_until date,
 currency_code char(3) NOT NULL DEFAULT 'AOA' CHECK(currency_code ~ '^[A-Z]{3}$'),
 subtotal numeric(18,2) NOT NULL DEFAULT 0 CHECK(subtotal>=0),
 tax_total numeric(18,2) NOT NULL DEFAULT 0 CHECK(tax_total>=0),
 total_amount numeric(18,2) NOT NULL DEFAULT 0 CHECK(total_amount>=0),
 delivery_days integer CHECK(delivery_days IS NULL OR delivery_days>=0),
 payment_terms text,
 status text NOT NULL DEFAULT 'received' CHECK(status IN ('requested','received','under_review','selected','rejected','expired')),
 attachment_path text,
 notes text,
 created_by uuid NOT NULL DEFAULT auth.uid(),
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 CONSTRAINT procurement_quotes_tenant_requisition_fk FOREIGN KEY(requisition_id,organization_id,facility_id)
   REFERENCES hospital.procurement_requisitions(id,organization_id,facility_id) ON DELETE RESTRICT,
 CONSTRAINT procurement_quotes_supplier_fk FOREIGN KEY(supplier_id,organization_id)
   REFERENCES pharmacy.suppliers(id,organization_id) ON DELETE RESTRICT
);
ALTER TABLE hospital.procurement_quotes ADD CONSTRAINT procurement_quotes_id_org_facility_uk UNIQUE(id,organization_id,facility_id);

CREATE TABLE IF NOT EXISTS hospital.procurement_quote_items (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL,
 facility_id uuid NOT NULL,
 quote_id uuid NOT NULL,
 requisition_item_id uuid NOT NULL,
 quantity numeric(18,3) NOT NULL CHECK(quantity>0),
 unit_price numeric(18,2) NOT NULL CHECK(unit_price>=0),
 tax_rate numeric(5,2) NOT NULL DEFAULT 0 CHECK(tax_rate BETWEEN 0 AND 100),
 line_total numeric(18,2) GENERATED ALWAYS AS (round(quantity*unit_price*(1+tax_rate/100),2)) STORED,
 created_at timestamptz NOT NULL DEFAULT now(),
 CONSTRAINT procurement_quote_items_quote_fk FOREIGN KEY(quote_id,organization_id,facility_id)
   REFERENCES hospital.procurement_quotes(id,organization_id,facility_id) ON DELETE RESTRICT,
 CONSTRAINT procurement_quote_items_requisition_item_fk FOREIGN KEY(requisition_item_id,organization_id,facility_id)
   REFERENCES hospital.procurement_requisition_items(id,organization_id,facility_id) ON DELETE RESTRICT
);
CREATE TABLE IF NOT EXISTS hospital.procurement_orders (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL,
 facility_id uuid NOT NULL,
 requisition_id uuid NOT NULL,
 quote_id uuid,
 supplier_id uuid NOT NULL,
 order_number text NOT NULL DEFAULT ('OC-'||to_char(now(),'YYYY')||'-'||lpad(nextval('hospital.procurement_order_seq')::text,6,'0')),
 order_date date NOT NULL DEFAULT current_date,
 expected_delivery_date date,
 currency_code char(3) NOT NULL DEFAULT 'AOA' CHECK(currency_code ~ '^[A-Z]{3}$'),
 subtotal numeric(18,2) NOT NULL DEFAULT 0 CHECK(subtotal>=0),
 tax_total numeric(18,2) NOT NULL DEFAULT 0 CHECK(tax_total>=0),
 total_amount numeric(18,2) NOT NULL DEFAULT 0 CHECK(total_amount>=0),
 status text NOT NULL DEFAULT 'draft' CHECK(status IN ('draft','pending_approval','approved','issued','partially_received','received','cancelled')),
 payment_terms text,
 delivery_terms text,
 notes text,
 created_by uuid NOT NULL DEFAULT auth.uid(),
 approved_by uuid REFERENCES auth.users(id),
 approved_at timestamptz,
 issued_at timestamptz,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 CONSTRAINT procurement_orders_org_number_uk UNIQUE(organization_id,order_number),
 CONSTRAINT procurement_orders_requisition_fk FOREIGN KEY(requisition_id,organization_id,facility_id)
   REFERENCES hospital.procurement_requisitions(id,organization_id,facility_id) ON DELETE RESTRICT,
 CONSTRAINT procurement_orders_quote_fk FOREIGN KEY(quote_id,organization_id,facility_id)
   REFERENCES hospital.procurement_quotes(id,organization_id,facility_id) ON DELETE RESTRICT,
 CONSTRAINT procurement_orders_supplier_fk FOREIGN KEY(supplier_id,organization_id)
   REFERENCES pharmacy.suppliers(id,organization_id) ON DELETE RESTRICT
);
ALTER TABLE hospital.procurement_orders ADD CONSTRAINT procurement_orders_id_org_facility_uk UNIQUE(id,organization_id,facility_id);

CREATE TABLE IF NOT EXISTS hospital.procurement_order_items (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL,
 facility_id uuid NOT NULL,
 order_id uuid NOT NULL,
 requisition_item_id uuid,
 item_description text NOT NULL,
 quantity_ordered numeric(18,3) NOT NULL CHECK(quantity_ordered>0),
 quantity_received numeric(18,3) NOT NULL DEFAULT 0 CHECK(quantity_received>=0 AND quantity_received<=quantity_ordered),
 unit_of_measure text NOT NULL DEFAULT 'un',
 unit_price numeric(18,2) NOT NULL CHECK(unit_price>=0),
 tax_rate numeric(5,2) NOT NULL DEFAULT 0 CHECK(tax_rate BETWEEN 0 AND 100),
 line_total numeric(18,2) GENERATED ALWAYS AS (round(quantity_ordered*unit_price*(1+tax_rate/100),2)) STORED,
 asset_id uuid,
 created_at timestamptz NOT NULL DEFAULT now(),
 CONSTRAINT procurement_order_items_order_fk FOREIGN KEY(order_id,organization_id,facility_id)
   REFERENCES hospital.procurement_orders(id,organization_id,facility_id) ON DELETE RESTRICT,
 CONSTRAINT procurement_order_items_req_item_fk FOREIGN KEY(requisition_item_id,organization_id,facility_id)
   REFERENCES hospital.procurement_requisition_items(id,organization_id,facility_id) ON DELETE RESTRICT,
 CONSTRAINT procurement_order_items_asset_fk FOREIGN KEY(asset_id,organization_id,facility_id)
   REFERENCES hospital.fixed_assets(id,organization_id,facility_id) ON DELETE RESTRICT
);

ALTER TABLE hospital.procurement_order_items ADD CONSTRAINT procurement_order_items_id_org_facility_uk UNIQUE(id,organization_id,facility_id);

CREATE TABLE IF NOT EXISTS hospital.procurement_receipts (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL,
 facility_id uuid NOT NULL,
 order_id uuid NOT NULL,
 receipt_number text NOT NULL DEFAULT ('REC-'||to_char(now(),'YYYY')||'-'||lpad(nextval('hospital.procurement_receipt_seq')::text,6,'0')),
 received_at timestamptz NOT NULL DEFAULT now(),
 received_by uuid NOT NULL DEFAULT auth.uid(),
 status text NOT NULL DEFAULT 'draft' CHECK(status IN ('draft','confirmed','rejected')),
 delivery_note_reference text,
 notes text,
 created_at timestamptz NOT NULL DEFAULT now(),
 CONSTRAINT procurement_receipts_org_number_uk UNIQUE(organization_id,receipt_number),
 CONSTRAINT procurement_receipts_order_fk FOREIGN KEY(order_id,organization_id,facility_id)
   REFERENCES hospital.procurement_orders(id,organization_id,facility_id) ON DELETE RESTRICT,
 CONSTRAINT procurement_receipts_id_org_facility_uk UNIQUE(id,organization_id,facility_id)
);

CREATE TABLE IF NOT EXISTS hospital.procurement_receipt_items (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL,
 facility_id uuid NOT NULL,
 receipt_id uuid NOT NULL,
 order_item_id uuid NOT NULL,
 quantity_received numeric(18,3) NOT NULL CHECK(quantity_received>0),
 condition text NOT NULL DEFAULT 'good' CHECK(condition IN ('good','damaged','incomplete','rejected')),
 notes text,
 created_at timestamptz NOT NULL DEFAULT now(),
 CONSTRAINT procurement_receipt_items_receipt_fk FOREIGN KEY(receipt_id,organization_id,facility_id)
   REFERENCES hospital.procurement_receipts(id,organization_id,facility_id) ON DELETE RESTRICT,
 CONSTRAINT procurement_receipt_items_order_item_fk FOREIGN KEY(order_item_id,organization_id,facility_id)
   REFERENCES hospital.procurement_order_items(id,organization_id,facility_id) ON DELETE RESTRICT
);

CREATE TABLE IF NOT EXISTS hospital.procurement_events (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
 facility_id uuid NOT NULL REFERENCES core.facilities(id) ON DELETE RESTRICT,
 entity_type text NOT NULL CHECK(entity_type IN ('requisition','quote','order','receipt','supplier')),
 entity_id uuid NOT NULL,
 event_type text NOT NULL,
 previous_status text,
 new_status text,
 event_note text,
 metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
 actor_user_id uuid DEFAULT auth.uid(),
 occurred_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS procurement_requisitions_org_status_date_idx ON hospital.procurement_requisitions(organization_id,status,created_at DESC);
CREATE INDEX IF NOT EXISTS procurement_requisitions_facility_department_idx ON hospital.procurement_requisitions(organization_id,facility_id,department_id);
CREATE INDEX IF NOT EXISTS procurement_items_requisition_idx ON hospital.procurement_requisition_items(organization_id,requisition_id);
CREATE INDEX IF NOT EXISTS procurement_quotes_requisition_idx ON hospital.procurement_quotes(organization_id,requisition_id,status);
CREATE INDEX IF NOT EXISTS procurement_orders_org_status_date_idx ON hospital.procurement_orders(organization_id,status,order_date DESC);
CREATE INDEX IF NOT EXISTS procurement_order_items_order_idx ON hospital.procurement_order_items(organization_id,order_id);
CREATE INDEX IF NOT EXISTS procurement_receipts_order_idx ON hospital.procurement_receipts(organization_id,order_id,received_at DESC);
CREATE INDEX IF NOT EXISTS procurement_events_entity_idx ON hospital.procurement_events(organization_id,entity_type,entity_id,occurred_at DESC);

DO $$
DECLARE t text;
BEGIN
 FOREACH t IN ARRAY ARRAY['procurement_requisitions','procurement_requisition_items','procurement_quotes','procurement_quote_items','procurement_orders','procurement_order_items','procurement_receipts','procurement_receipt_items','procurement_events']
 LOOP
  EXECUTE format('ALTER TABLE hospital.%I ENABLE ROW LEVEL SECURITY',t);
  EXECUTE format('ALTER TABLE hospital.%I FORCE ROW LEVEL SECURITY',t);
 END LOOP;
END $$;

DROP POLICY IF EXISTS procurement_supplier_read ON pharmacy.suppliers;
CREATE POLICY procurement_supplier_read ON pharmacy.suppliers FOR SELECT TO authenticated
USING (core.has_org_permission(organization_id,'procurement.supplier.read') OR core.has_org_permission(organization_id,'procurement.supplier.manage'));
DROP POLICY IF EXISTS procurement_supplier_insert ON pharmacy.suppliers;
CREATE POLICY procurement_supplier_insert ON pharmacy.suppliers FOR INSERT TO authenticated
WITH CHECK (core.has_org_permission(organization_id,'procurement.supplier.manage'));
DROP POLICY IF EXISTS procurement_supplier_update ON pharmacy.suppliers;
CREATE POLICY procurement_supplier_update ON pharmacy.suppliers FOR UPDATE TO authenticated
USING (core.has_org_permission(organization_id,'procurement.supplier.manage'))
WITH CHECK (core.has_org_permission(organization_id,'procurement.supplier.manage'));

DROP POLICY IF EXISTS procurement_requisitions_read ON hospital.procurement_requisitions;
CREATE POLICY procurement_requisitions_read ON hospital.procurement_requisitions FOR SELECT TO authenticated
USING (core.has_org_permission(organization_id,'procurement.read') OR (requester_user_id=auth.uid() AND core.has_org_permission(organization_id,'procurement.requisition.create')));
DROP POLICY IF EXISTS procurement_requisitions_insert ON hospital.procurement_requisitions;
CREATE POLICY procurement_requisitions_insert ON hospital.procurement_requisitions FOR INSERT TO authenticated
WITH CHECK (requester_user_id=auth.uid() AND core.has_org_permission(organization_id,'procurement.requisition.create') AND core.has_facility_department_access(organization_id,facility_id,department_id));
DROP POLICY IF EXISTS procurement_requisitions_update ON hospital.procurement_requisitions;
CREATE POLICY procurement_requisitions_update ON hospital.procurement_requisitions FOR UPDATE TO authenticated
USING (core.has_org_permission(organization_id,'procurement.requisition.manage') OR (requester_user_id=auth.uid() AND status='draft' AND core.has_org_permission(organization_id,'procurement.requisition.create')))
WITH CHECK (core.has_org_permission(organization_id,'procurement.requisition.manage') OR (requester_user_id=auth.uid() AND status IN ('draft','submitted') AND core.has_org_permission(organization_id,'procurement.requisition.create')));

DROP POLICY IF EXISTS procurement_requisition_items_read ON hospital.procurement_requisition_items;
CREATE POLICY procurement_requisition_items_read ON hospital.procurement_requisition_items FOR SELECT TO authenticated
USING (core.has_org_permission(organization_id,'procurement.read') OR core.has_org_permission(organization_id,'procurement.requisition.manage') OR core.has_org_permission(organization_id,'procurement.requisition.create'));
DROP POLICY IF EXISTS procurement_requisition_items_manage ON hospital.procurement_requisition_items;
CREATE POLICY procurement_requisition_items_manage ON hospital.procurement_requisition_items FOR ALL TO authenticated
USING (core.has_org_permission(organization_id,'procurement.requisition.manage') OR core.has_org_permission(organization_id,'procurement.requisition.create'))
WITH CHECK (core.has_org_permission(organization_id,'procurement.requisition.manage') OR core.has_org_permission(organization_id,'procurement.requisition.create'));

DROP POLICY IF EXISTS procurement_quotes_read ON hospital.procurement_quotes;
CREATE POLICY procurement_quotes_read ON hospital.procurement_quotes FOR SELECT TO authenticated
USING (core.has_org_permission(organization_id,'procurement.read') OR core.has_org_permission(organization_id,'procurement.quote.manage'));
DROP POLICY IF EXISTS procurement_quotes_manage ON hospital.procurement_quotes;
CREATE POLICY procurement_quotes_manage ON hospital.procurement_quotes FOR ALL TO authenticated
USING (core.has_org_permission(organization_id,'procurement.quote.manage'))
WITH CHECK (core.has_org_permission(organization_id,'procurement.quote.manage'));

DROP POLICY IF EXISTS procurement_quote_items_read ON hospital.procurement_quote_items;
CREATE POLICY procurement_quote_items_read ON hospital.procurement_quote_items FOR SELECT TO authenticated
USING (core.has_org_permission(organization_id,'procurement.read') OR core.has_org_permission(organization_id,'procurement.quote.manage'));
DROP POLICY IF EXISTS procurement_quote_items_manage ON hospital.procurement_quote_items;
CREATE POLICY procurement_quote_items_manage ON hospital.procurement_quote_items FOR ALL TO authenticated
USING (core.has_org_permission(organization_id,'procurement.quote.manage'))
WITH CHECK (core.has_org_permission(organization_id,'procurement.quote.manage'));

DROP POLICY IF EXISTS procurement_orders_read ON hospital.procurement_orders;
CREATE POLICY procurement_orders_read ON hospital.procurement_orders FOR SELECT TO authenticated
USING (core.has_org_permission(organization_id,'procurement.read') OR core.has_org_permission(organization_id,'procurement.order.manage'));
DROP POLICY IF EXISTS procurement_orders_insert ON hospital.procurement_orders;
CREATE POLICY procurement_orders_insert ON hospital.procurement_orders FOR INSERT TO authenticated
WITH CHECK (core.has_org_permission(organization_id,'procurement.order.manage'));
DROP POLICY IF EXISTS procurement_orders_update ON hospital.procurement_orders;
CREATE POLICY procurement_orders_update ON hospital.procurement_orders FOR UPDATE TO authenticated
USING (core.has_org_permission(organization_id,'procurement.order.manage') OR core.has_org_permission(organization_id,'procurement.order.approve'))
WITH CHECK (core.has_org_permission(organization_id,'procurement.order.manage') OR core.has_org_permission(organization_id,'procurement.order.approve'));

DROP POLICY IF EXISTS procurement_order_items_read ON hospital.procurement_order_items;
CREATE POLICY procurement_order_items_read ON hospital.procurement_order_items FOR SELECT TO authenticated
USING (core.has_org_permission(organization_id,'procurement.read') OR core.has_org_permission(organization_id,'procurement.order.manage'));
DROP POLICY IF EXISTS procurement_order_items_manage ON hospital.procurement_order_items;
CREATE POLICY procurement_order_items_manage ON hospital.procurement_order_items FOR ALL TO authenticated
USING (core.has_org_permission(organization_id,'procurement.order.manage'))
WITH CHECK (core.has_org_permission(organization_id,'procurement.order.manage'));

DROP POLICY IF EXISTS procurement_receipts_read ON hospital.procurement_receipts;
CREATE POLICY procurement_receipts_read ON hospital.procurement_receipts FOR SELECT TO authenticated
USING (core.has_org_permission(organization_id,'procurement.read') OR core.has_org_permission(organization_id,'procurement.receipt.manage'));
DROP POLICY IF EXISTS procurement_receipts_manage ON hospital.procurement_receipts;
CREATE POLICY procurement_receipts_manage ON hospital.procurement_receipts FOR ALL TO authenticated
USING (core.has_org_permission(organization_id,'procurement.receipt.manage'))
WITH CHECK (core.has_org_permission(organization_id,'procurement.receipt.manage'));

DROP POLICY IF EXISTS procurement_receipt_items_read ON hospital.procurement_receipt_items;
CREATE POLICY procurement_receipt_items_read ON hospital.procurement_receipt_items FOR SELECT TO authenticated
USING (core.has_org_permission(organization_id,'procurement.read') OR core.has_org_permission(organization_id,'procurement.receipt.manage'));
DROP POLICY IF EXISTS procurement_receipt_items_manage ON hospital.procurement_receipt_items;
CREATE POLICY procurement_receipt_items_manage ON hospital.procurement_receipt_items FOR ALL TO authenticated
USING (core.has_org_permission(organization_id,'procurement.receipt.manage'))
WITH CHECK (core.has_org_permission(organization_id,'procurement.receipt.manage'));

DROP POLICY IF EXISTS procurement_events_read ON hospital.procurement_events;
CREATE POLICY procurement_events_read ON hospital.procurement_events FOR SELECT TO authenticated
USING (core.has_org_permission(organization_id,'procurement.read'));
DROP POLICY IF EXISTS procurement_events_insert ON hospital.procurement_events;
CREATE POLICY procurement_events_insert ON hospital.procurement_events FOR INSERT TO authenticated
WITH CHECK (core.has_org_permission(organization_id,'procurement.requisition.manage') OR core.has_org_permission(organization_id,'procurement.order.manage') OR core.has_org_permission(organization_id,'procurement.receipt.manage'));

REVOKE ALL ON hospital.procurement_requisitions,hospital.procurement_requisition_items,hospital.procurement_quotes,hospital.procurement_quote_items,hospital.procurement_orders,hospital.procurement_order_items,hospital.procurement_receipts,hospital.procurement_receipt_items,hospital.procurement_events FROM anon;
GRANT SELECT,INSERT,UPDATE ON hospital.procurement_requisitions,hospital.procurement_requisition_items TO authenticated;
GRANT SELECT,INSERT,UPDATE ON hospital.procurement_quotes,hospital.procurement_quote_items,hospital.procurement_orders,hospital.procurement_order_items,hospital.procurement_receipts,hospital.procurement_receipt_items TO authenticated;
GRANT SELECT,INSERT ON hospital.procurement_events TO authenticated;
GRANT USAGE,SELECT ON SEQUENCE hospital.procurement_requisition_seq,hospital.procurement_order_seq,hospital.procurement_receipt_seq TO authenticated;

COMMIT;