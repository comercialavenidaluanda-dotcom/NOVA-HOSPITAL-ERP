-- OT-019: operational fixed-asset register, custody and lifecycle history.
-- Additive migration: does not alter existing clinical, pharmacy or maintenance tables.
BEGIN;

CREATE TABLE IF NOT EXISTS hospital.fixed_assets (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
  facility_id uuid NOT NULL REFERENCES core.facilities(id) ON DELETE RESTRICT,
  department_id uuid REFERENCES core.departments(id) ON DELETE SET NULL,
  asset_code text NOT NULL,
  asset_name text NOT NULL,
  category text NOT NULL,
  subcategory text,
  description text,
  brand text,
  model text,
  serial_number text,
  barcode text,
  acquisition_date date,
  acquisition_cost numeric(18,2) CHECK (acquisition_cost IS NULL OR acquisition_cost >= 0),
  currency_code char(3) NOT NULL DEFAULT 'AOA',
  supplier_name text,
  invoice_reference text,
  funding_source text,
  useful_life_months integer CHECK (useful_life_months IS NULL OR useful_life_months > 0),
  residual_value numeric(18,2) NOT NULL DEFAULT 0 CHECK (residual_value >= 0),
  depreciation_method text NOT NULL DEFAULT 'straight_line'
    CHECK (depreciation_method IN ('straight_line','none')),
  asset_condition text NOT NULL DEFAULT 'good'
    CHECK (asset_condition IN ('new','good','fair','poor','out_of_service','disposed')),
  operational_status text NOT NULL DEFAULT 'active'
    CHECK (operational_status IN ('active','in_maintenance','inactive','transferred','disposed','written_off')),
  location_label text,
  warranty_start date,
  warranty_end date,
  last_inventory_at timestamptz,
  next_inventory_due date,
  disposal_date date,
  disposal_reason text,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_by uuid NOT NULL DEFAULT auth.uid(),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fixed_assets_org_code_uk UNIQUE (organization_id, asset_code),
  CONSTRAINT fixed_assets_tenant_identity_uk UNIQUE (id, organization_id, facility_id),
  CONSTRAINT fixed_assets_currency_ck CHECK (currency_code ~ '^[A-Z]{3}$'),
  CONSTRAINT fixed_assets_residual_cost_ck CHECK (acquisition_cost IS NULL OR residual_value <= acquisition_cost),
  CONSTRAINT fixed_assets_warranty_dates_ck CHECK (warranty_end IS NULL OR warranty_start IS NULL OR warranty_end >= warranty_start),
  CONSTRAINT fixed_assets_disposal_ck CHECK ((operational_status NOT IN ('disposed','written_off')) OR disposal_date IS NOT NULL)
);

CREATE INDEX IF NOT EXISTS fixed_assets_facility_status_idx
  ON hospital.fixed_assets (organization_id, facility_id, operational_status);
CREATE INDEX IF NOT EXISTS fixed_assets_department_idx
  ON hospital.fixed_assets (organization_id, department_id);
CREATE INDEX IF NOT EXISTS fixed_assets_serial_idx
  ON hospital.fixed_assets (organization_id, serial_number) WHERE serial_number IS NOT NULL;
CREATE INDEX IF NOT EXISTS fixed_assets_barcode_idx
  ON hospital.fixed_assets (organization_id, barcode) WHERE barcode IS NOT NULL;

CREATE TABLE IF NOT EXISTS hospital.fixed_asset_assignments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
  facility_id uuid NOT NULL REFERENCES core.facilities(id) ON DELETE RESTRICT,
  asset_id uuid NOT NULL,
  department_id uuid REFERENCES core.departments(id) ON DELETE SET NULL,
  assigned_to_user_id uuid,
  assigned_to_name text NOT NULL,
  assigned_at timestamptz NOT NULL DEFAULT now(),
  returned_at timestamptz,
  assignment_condition text NOT NULL DEFAULT 'good'
    CHECK (assignment_condition IN ('new','good','fair','poor','damaged')),
  return_condition text CHECK (return_condition IS NULL OR return_condition IN ('new','good','fair','poor','damaged')),
  custody_terms text,
  handover_document_id uuid,
  returned_document_id uuid,
  created_by uuid NOT NULL DEFAULT auth.uid(),
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fixed_asset_assignment_dates_ck CHECK (returned_at IS NULL OR returned_at >= assigned_at),
  CONSTRAINT fixed_asset_assignment_tenant_fk FOREIGN KEY (asset_id, organization_id, facility_id)
    REFERENCES hospital.fixed_assets(id, organization_id, facility_id) ON DELETE RESTRICT
);
CREATE UNIQUE INDEX IF NOT EXISTS fixed_asset_one_active_assignment_uidx
  ON hospital.fixed_asset_assignments(asset_id) WHERE returned_at IS NULL;
CREATE INDEX IF NOT EXISTS fixed_asset_assignments_org_asset_idx
  ON hospital.fixed_asset_assignments(organization_id, asset_id, assigned_at DESC);

CREATE TABLE IF NOT EXISTS hospital.fixed_asset_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
  facility_id uuid NOT NULL REFERENCES core.facilities(id) ON DELETE RESTRICT,
  asset_id uuid NOT NULL,
  event_type text NOT NULL CHECK (event_type IN (
    'registered','updated','assigned','returned','transferred','condition_changed',
    'maintenance_started','maintenance_completed','inventoried','disposed','written_off'
  )),
  previous_value jsonb,
  new_value jsonb,
  event_note text,
  related_maintenance_request_id uuid REFERENCES hospital.maintenance_requests(id) ON DELETE SET NULL,
  actor_user_id uuid DEFAULT auth.uid(),
  occurred_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fixed_asset_event_tenant_fk FOREIGN KEY (asset_id, organization_id, facility_id)
    REFERENCES hospital.fixed_assets(id, organization_id, facility_id) ON DELETE RESTRICT
);
CREATE INDEX IF NOT EXISTS fixed_asset_events_asset_time_idx
  ON hospital.fixed_asset_events(organization_id, asset_id, occurred_at DESC);

-- Reuse the existing organization permission model; role assignment remains an administrator action.
INSERT INTO core.permissions(permission_code, domain, description)
VALUES
 ('maintenance.asset.read','maintenance','Consultar o cadastro patrimonial autorizado.'),
 ('maintenance.asset.manage','maintenance','Criar e gerir bens patrimoniais, afectações e ciclo de vida.')
ON CONFLICT (permission_code) DO NOTHING;

ALTER TABLE hospital.fixed_assets ENABLE ROW LEVEL SECURITY;
ALTER TABLE hospital.fixed_assets FORCE ROW LEVEL SECURITY;
ALTER TABLE hospital.fixed_asset_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE hospital.fixed_asset_assignments FORCE ROW LEVEL SECURITY;
ALTER TABLE hospital.fixed_asset_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE hospital.fixed_asset_events FORCE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS fixed_assets_read ON hospital.fixed_assets;
CREATE POLICY fixed_assets_read ON hospital.fixed_assets FOR SELECT TO authenticated
USING (core.is_org_member(organization_id) AND (
  core.has_org_permission(organization_id,'maintenance.asset.read')
  OR core.has_org_permission(organization_id,'maintenance.asset.manage')
));

DROP POLICY IF EXISTS fixed_assets_insert ON hospital.fixed_assets;
CREATE POLICY fixed_assets_insert ON hospital.fixed_assets FOR INSERT TO authenticated
WITH CHECK (core.has_org_permission(organization_id,'maintenance.asset.manage'));

DROP POLICY IF EXISTS fixed_assets_update ON hospital.fixed_assets;
CREATE POLICY fixed_assets_update ON hospital.fixed_assets FOR UPDATE TO authenticated
USING (core.has_org_permission(organization_id,'maintenance.asset.manage'))
WITH CHECK (core.has_org_permission(organization_id,'maintenance.asset.manage'));

DROP POLICY IF EXISTS fixed_assets_delete ON hospital.fixed_assets;
CREATE POLICY fixed_assets_delete ON hospital.fixed_assets FOR DELETE TO authenticated
USING (core.has_org_permission(organization_id,'maintenance.asset.manage'));

DROP POLICY IF EXISTS fixed_asset_assignments_read ON hospital.fixed_asset_assignments;
CREATE POLICY fixed_asset_assignments_read ON hospital.fixed_asset_assignments FOR SELECT TO authenticated
USING (core.is_org_member(organization_id) AND (
  core.has_org_permission(organization_id,'maintenance.asset.read')
  OR core.has_org_permission(organization_id,'maintenance.asset.manage')
));

DROP POLICY IF EXISTS fixed_asset_assignments_manage ON hospital.fixed_asset_assignments;
CREATE POLICY fixed_asset_assignments_manage ON hospital.fixed_asset_assignments FOR ALL TO authenticated
USING (core.has_org_permission(organization_id,'maintenance.asset.manage'))
WITH CHECK (core.has_org_permission(organization_id,'maintenance.asset.manage'));

DROP POLICY IF EXISTS fixed_asset_events_read ON hospital.fixed_asset_events;
CREATE POLICY fixed_asset_events_read ON hospital.fixed_asset_events FOR SELECT TO authenticated
USING (core.is_org_member(organization_id) AND (
  core.has_org_permission(organization_id,'maintenance.asset.read')
  OR core.has_org_permission(organization_id,'maintenance.asset.manage')
));

DROP POLICY IF EXISTS fixed_asset_events_insert ON hospital.fixed_asset_events;
CREATE POLICY fixed_asset_events_insert ON hospital.fixed_asset_events FOR INSERT TO authenticated
WITH CHECK (core.has_org_permission(organization_id,'maintenance.asset.manage'));

REVOKE ALL ON hospital.fixed_assets, hospital.fixed_asset_assignments, hospital.fixed_asset_events FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON hospital.fixed_assets, hospital.fixed_asset_assignments TO authenticated;
GRANT SELECT, INSERT ON hospital.fixed_asset_events TO authenticated;

COMMIT;
