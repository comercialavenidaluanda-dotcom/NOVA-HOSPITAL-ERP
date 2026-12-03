ALTER TABLE clinical.diagnostic_catalog_parameters
  ADD CONSTRAINT diagnostic_catalog_parameters_id_org_uq
  UNIQUE (id, organization_id);

CREATE TABLE clinical.diagnostic_parameter_reference_ranges (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
  catalog_parameter_id uuid NOT NULL,
  age_min_days integer,
  age_max_days integer,
  sex_scope text NOT NULL DEFAULT 'any'
    CHECK (sex_scope IN ('any','male','female')),
  method text,
  unit text,
  reference_low numeric,
  reference_high numeric,
  critical_low numeric,
  critical_high numeric,
  reference_text text,
  effective_from date NOT NULL DEFAULT current_date,
  effective_to date,
  active boolean NOT NULL DEFAULT true,
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL DEFAULT auth.uid(),
  updated_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT diagnostic_reference_parameter_org_fk
    FOREIGN KEY (catalog_parameter_id, organization_id)
    REFERENCES clinical.diagnostic_catalog_parameters(id, organization_id) ON DELETE CASCADE,
  CONSTRAINT diagnostic_reference_age_ck CHECK (age_min_days IS NULL OR age_min_days >= 0),
  CONSTRAINT diagnostic_reference_age_order_ck CHECK (age_min_days IS NULL OR age_max_days IS NULL OR age_min_days <= age_max_days),
  CONSTRAINT diagnostic_reference_range_ck CHECK (reference_low IS NULL OR reference_high IS NULL OR reference_low <= reference_high),
  CONSTRAINT diagnostic_reference_critical_ck CHECK (critical_low IS NULL OR critical_high IS NULL OR critical_low <= critical_high),
  CONSTRAINT diagnostic_reference_effective_ck CHECK (effective_to IS NULL OR effective_to >= effective_from),
  CONSTRAINT diagnostic_reference_content_ck CHECK (
    reference_low IS NOT NULL OR reference_high IS NOT NULL OR nullif(btrim(reference_text), '') IS NOT NULL
  )
);

CREATE INDEX diagnostic_reference_lookup_idx
  ON clinical.diagnostic_parameter_reference_ranges
  (organization_id, catalog_parameter_id, active, sex_scope, age_min_days, age_max_days);
CREATE INDEX diagnostic_reference_effective_idx
  ON clinical.diagnostic_parameter_reference_ranges
  (organization_id, catalog_parameter_id, effective_from, effective_to)
  WHERE active = true;

ALTER TABLE clinical.diagnostic_parameter_reference_ranges ENABLE ROW LEVEL SECURITY;

CREATE POLICY diagnostic_reference_ranges_read_scoped
ON clinical.diagnostic_parameter_reference_ranges
FOR SELECT TO authenticated
USING (
  core.has_org_permission(diagnostic_parameter_reference_ranges.organization_id, 'diagnostics.orders.read')
  AND EXISTS (
    SELECT 1
    FROM clinical.diagnostic_catalog_parameters p
    JOIN clinical.diagnostic_catalog_items c
      ON c.id = p.catalog_item_id AND c.organization_id = p.organization_id
    WHERE p.id = diagnostic_parameter_reference_ranges.catalog_parameter_id
      AND p.organization_id = diagnostic_parameter_reference_ranges.organization_id
      AND (
        core.has_org_permission(diagnostic_parameter_reference_ranges.organization_id, 'clinical.scope.override')
        OR EXISTS (
          SELECT 1 FROM core.user_facilities uf
          WHERE uf.organization_id = c.organization_id
            AND uf.facility_id = c.facility_id
            AND uf.user_id = (SELECT auth.uid())
        )
      )
  )
);

CREATE POLICY diagnostic_reference_ranges_manage_scoped
ON clinical.diagnostic_parameter_reference_ranges
FOR ALL TO authenticated
USING (
  core.has_org_permission(diagnostic_parameter_reference_ranges.organization_id, 'diagnostics.catalog.manage')
  AND EXISTS (
    SELECT 1
    FROM clinical.diagnostic_catalog_parameters p
    JOIN clinical.diagnostic_catalog_items c
      ON c.id = p.catalog_item_id AND c.organization_id = p.organization_id
    WHERE p.id = diagnostic_parameter_reference_ranges.catalog_parameter_id
      AND p.organization_id = diagnostic_parameter_reference_ranges.organization_id
      AND EXISTS (
        SELECT 1 FROM core.user_facilities uf
        WHERE uf.organization_id = c.organization_id
          AND uf.facility_id = c.facility_id
          AND uf.user_id = (SELECT auth.uid())
      )
  )
)
WITH CHECK (
  core.has_org_permission(diagnostic_parameter_reference_ranges.organization_id, 'diagnostics.catalog.manage')
  AND EXISTS (
    SELECT 1
    FROM clinical.diagnostic_catalog_parameters p
    JOIN clinical.diagnostic_catalog_items c
      ON c.id = p.catalog_item_id AND c.organization_id = p.organization_id
    WHERE p.id = diagnostic_parameter_reference_ranges.catalog_parameter_id
      AND p.organization_id = diagnostic_parameter_reference_ranges.organization_id
      AND EXISTS (
        SELECT 1 FROM core.user_facilities uf
        WHERE uf.organization_id = c.organization_id
          AND uf.facility_id = c.facility_id
          AND uf.user_id = (SELECT auth.uid())
      )
  )
);

GRANT SELECT, INSERT, UPDATE, DELETE
ON clinical.diagnostic_parameter_reference_ranges TO authenticated;
