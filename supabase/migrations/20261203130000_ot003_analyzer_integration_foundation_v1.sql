-- OT-003: analyzer interface and result-message integration foundation.
-- Additive only: existing equipment, catalog, order and specimen records are preserved.

CREATE TABLE clinical.diagnostic_equipment_interfaces (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
  facility_id uuid NOT NULL REFERENCES core.facilities(id) ON DELETE RESTRICT,
  equipment_id uuid NOT NULL,
  protocol text NOT NULL CHECK (protocol IN ('hl7_v2','astm_e1381','astm_e1394','vendor_tcp','serial','manual')),
  connection_mode text NOT NULL DEFAULT 'bidirectional'
    CHECK (connection_mode IN ('bidirectional','inbound_only','outbound_only')),
  integration_status text NOT NULL DEFAULT 'planned'
    CHECK (integration_status IN ('planned','configuring','testing','connected','paused','error')),
  connection_host text,
  connection_port integer CHECK (connection_port IS NULL OR connection_port BETWEEN 1 AND 65535),
  endpoint_name text,
  credential_reference text,
  vendor_software_version text,
  interface_version text,
  configuration_notes text,
  last_seen_at timestamptz,
  last_error_code text,
  created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id),
  updated_by uuid REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT diagnostic_equipment_interfaces_equipment_fk
    FOREIGN KEY (equipment_id, organization_id, facility_id)
    REFERENCES clinical.diagnostic_equipment(id, organization_id, facility_id) ON DELETE RESTRICT,
  CONSTRAINT diagnostic_equipment_interfaces_equipment_uq UNIQUE (equipment_id),
  CONSTRAINT diagnostic_equipment_interfaces_org_id_uq UNIQUE (id, organization_id, facility_id),
  CONSTRAINT diagnostic_equipment_interfaces_host_port_check
    CHECK ((connection_host IS NULL AND connection_port IS NULL) OR
           (connection_host IS NOT NULL AND connection_port IS NOT NULL))
);

CREATE TABLE clinical.diagnostic_equipment_test_mappings (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
  facility_id uuid NOT NULL REFERENCES core.facilities(id) ON DELETE RESTRICT,
  equipment_id uuid NOT NULL,
  catalog_item_id uuid NOT NULL,
  equipment_test_code text NOT NULL CHECK (length(btrim(equipment_test_code)) BETWEEN 1 AND 80),
  equipment_test_name text,
  sample_type text,
  analyzer_method text,
  analyzer_unit text,
  active boolean NOT NULL DEFAULT true,
  mapping_version integer NOT NULL DEFAULT 1 CHECK (mapping_version > 0),
  notes text,
  created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id),
  updated_by uuid REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT diagnostic_equipment_test_mappings_equipment_fk
    FOREIGN KEY (equipment_id, organization_id, facility_id)
    REFERENCES clinical.diagnostic_equipment(id, organization_id, facility_id) ON DELETE RESTRICT,
  CONSTRAINT diagnostic_equipment_test_mappings_catalog_fk
    FOREIGN KEY (catalog_item_id, organization_id)
    REFERENCES clinical.diagnostic_catalog_items(id, organization_id) ON DELETE RESTRICT,
  CONSTRAINT diagnostic_equipment_test_mappings_code_uq
    UNIQUE (equipment_id, equipment_test_code),
  CONSTRAINT diagnostic_equipment_test_mappings_id_scope_uq
    UNIQUE (id, organization_id, facility_id)
);

CREATE TABLE clinical.diagnostic_analyzer_message_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
  facility_id uuid NOT NULL REFERENCES core.facilities(id) ON DELETE RESTRICT,
  equipment_id uuid NOT NULL,
  direction text NOT NULL CHECK (direction IN ('outbound','inbound')),
  protocol text NOT NULL CHECK (protocol IN ('hl7_v2','astm_e1381','astm_e1394','vendor_tcp','serial')),
  message_type text NOT NULL,
  message_control_id text,
  payload_sha256 text CHECK (payload_sha256 IS NULL OR payload_sha256 ~ '^[0-9a-f]{64}$'),
  processing_status text NOT NULL DEFAULT 'received'
    CHECK (processing_status IN ('queued','sent','received','processed','rejected','failed','retry_pending')),
  attempt_count integer NOT NULL DEFAULT 0 CHECK (attempt_count >= 0),
  error_code text,
  received_at timestamptz,
  processed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT diagnostic_analyzer_message_equipment_fk
    FOREIGN KEY (equipment_id, organization_id, facility_id)
    REFERENCES clinical.diagnostic_equipment(id, organization_id, facility_id) ON DELETE RESTRICT
);

CREATE UNIQUE INDEX diagnostic_analyzer_message_idempotency_idx
  ON clinical.diagnostic_analyzer_message_events(equipment_id, message_control_id)
  WHERE message_control_id IS NOT NULL;
CREATE INDEX diagnostic_equipment_interfaces_scope_status_idx
  ON clinical.diagnostic_equipment_interfaces(organization_id, facility_id, integration_status);
CREATE INDEX diagnostic_equipment_test_mappings_catalog_idx
  ON clinical.diagnostic_equipment_test_mappings(organization_id, catalog_item_id, active);
CREATE INDEX diagnostic_equipment_test_mappings_equipment_idx
  ON clinical.diagnostic_equipment_test_mappings(organization_id, equipment_id, active);
CREATE INDEX diagnostic_analyzer_message_events_equipment_date_idx
  ON clinical.diagnostic_analyzer_message_events(organization_id, equipment_id, created_at DESC);
CREATE INDEX diagnostic_analyzer_message_events_status_idx
  ON clinical.diagnostic_analyzer_message_events(organization_id, processing_status, created_at DESC);

ALTER TABLE clinical.diagnostic_equipment_interfaces ENABLE ROW LEVEL SECURITY;
ALTER TABLE clinical.diagnostic_equipment_interfaces FORCE ROW LEVEL SECURITY;
ALTER TABLE clinical.diagnostic_equipment_test_mappings ENABLE ROW LEVEL SECURITY;
ALTER TABLE clinical.diagnostic_equipment_test_mappings FORCE ROW LEVEL SECURITY;
ALTER TABLE clinical.diagnostic_analyzer_message_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE clinical.diagnostic_analyzer_message_events FORCE ROW LEVEL SECURITY;

CREATE POLICY diagnostic_equipment_interfaces_read
  ON clinical.diagnostic_equipment_interfaces FOR SELECT TO authenticated
  USING (
    core.has_org_permission(organization_id,'diagnostics.catalog.manage')
    AND (core.has_org_permission(organization_id,'clinical.scope.override')
      OR core.has_facility_department_access(organization_id,facility_id,NULL))
  );
CREATE POLICY diagnostic_equipment_interfaces_insert
  ON clinical.diagnostic_equipment_interfaces FOR INSERT TO authenticated
  WITH CHECK (
    core.has_org_permission(organization_id,'diagnostics.catalog.manage')
    AND created_by = auth.uid()
    AND (core.has_org_permission(organization_id,'clinical.scope.override')
      OR core.has_facility_department_access(organization_id,facility_id,NULL))
  );
CREATE POLICY diagnostic_equipment_interfaces_update
  ON clinical.diagnostic_equipment_interfaces FOR UPDATE TO authenticated
  USING (
    core.has_org_permission(organization_id,'diagnostics.catalog.manage')
    AND (core.has_org_permission(organization_id,'clinical.scope.override')
      OR core.has_facility_department_access(organization_id,facility_id,NULL))
  )
  WITH CHECK (
    core.has_org_permission(organization_id,'diagnostics.catalog.manage')
    AND (core.has_org_permission(organization_id,'clinical.scope.override')
      OR core.has_facility_department_access(organization_id,facility_id,NULL))
  );

CREATE POLICY diagnostic_equipment_test_mappings_read
  ON clinical.diagnostic_equipment_test_mappings FOR SELECT TO authenticated
  USING (
    core.has_org_permission(organization_id,'diagnostics.orders.read')
    AND (core.has_org_permission(organization_id,'clinical.scope.override')
      OR core.has_facility_department_access(organization_id,facility_id,NULL))
  );
CREATE POLICY diagnostic_equipment_test_mappings_insert
  ON clinical.diagnostic_equipment_test_mappings FOR INSERT TO authenticated
  WITH CHECK (
    core.has_org_permission(organization_id,'diagnostics.catalog.manage')
    AND created_by = auth.uid()
    AND (core.has_org_permission(organization_id,'clinical.scope.override')
      OR core.has_facility_department_access(organization_id,facility_id,NULL))
  );
CREATE POLICY diagnostic_equipment_test_mappings_update
  ON clinical.diagnostic_equipment_test_mappings FOR UPDATE TO authenticated
  USING (
    core.has_org_permission(organization_id,'diagnostics.catalog.manage')
    AND (core.has_org_permission(organization_id,'clinical.scope.override')
      OR core.has_facility_department_access(organization_id,facility_id,NULL))
  )
  WITH CHECK (
    core.has_org_permission(organization_id,'diagnostics.catalog.manage')
    AND (core.has_org_permission(organization_id,'clinical.scope.override')
      OR core.has_facility_department_access(organization_id,facility_id,NULL))
  );

CREATE POLICY diagnostic_analyzer_message_events_read
  ON clinical.diagnostic_analyzer_message_events FOR SELECT TO authenticated
  USING (
    core.has_org_permission(organization_id,'diagnostics.catalog.manage')
    AND (core.has_org_permission(organization_id,'clinical.scope.override')
      OR core.has_facility_department_access(organization_id,facility_id,NULL))
  );

GRANT SELECT, INSERT, UPDATE ON clinical.diagnostic_equipment_interfaces TO authenticated;
GRANT SELECT, INSERT, UPDATE ON clinical.diagnostic_equipment_test_mappings TO authenticated;
GRANT SELECT ON clinical.diagnostic_analyzer_message_events TO authenticated;
GRANT INSERT ON clinical.diagnostic_analyzer_message_events TO service_role;
REVOKE UPDATE, DELETE ON clinical.diagnostic_analyzer_message_events FROM authenticated, service_role;
