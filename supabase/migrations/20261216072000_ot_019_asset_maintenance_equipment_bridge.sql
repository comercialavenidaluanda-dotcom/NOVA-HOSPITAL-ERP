-- OT-019 integration: link patrimonial assets to maintenance and diagnostic equipment.
BEGIN;
ALTER TABLE hospital.maintenance_requests
  ADD COLUMN IF NOT EXISTS asset_id uuid;

ALTER TABLE hospital.maintenance_requests
  ADD CONSTRAINT maintenance_requests_asset_tenant_fk
  FOREIGN KEY (asset_id, organization_id, facility_id)
  REFERENCES hospital.fixed_assets(id, organization_id, facility_id)
  ON DELETE RESTRICT;

CREATE INDEX IF NOT EXISTS maintenance_requests_asset_idx
  ON hospital.maintenance_requests(organization_id, asset_id, requested_at DESC)
  WHERE asset_id IS NOT NULL;

-- Diagnostic equipment keeps its specialised calibration and analyser data.
-- The patrimonial register owns acquisition/custody/depreciation data.
ALTER TABLE clinical.diagnostic_equipment
  ADD COLUMN IF NOT EXISTS fixed_asset_id uuid;

ALTER TABLE clinical.diagnostic_equipment
  ADD CONSTRAINT diagnostic_equipment_fixed_asset_tenant_fk
  FOREIGN KEY (fixed_asset_id, organization_id, facility_id)
  REFERENCES hospital.fixed_assets(id, organization_id, facility_id)
  ON DELETE RESTRICT;

CREATE UNIQUE INDEX IF NOT EXISTS diagnostic_equipment_fixed_asset_uidx
  ON clinical.diagnostic_equipment(fixed_asset_id)
  WHERE fixed_asset_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS diagnostic_equipment_fixed_asset_org_idx
  ON clinical.diagnostic_equipment(organization_id, facility_id, fixed_asset_id)
  WHERE fixed_asset_id IS NOT NULL;
COMMIT;