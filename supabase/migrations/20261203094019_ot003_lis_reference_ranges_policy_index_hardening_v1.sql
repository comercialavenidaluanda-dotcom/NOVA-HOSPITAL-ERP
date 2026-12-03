DROP POLICY diagnostic_reference_ranges_manage_scoped
ON clinical.diagnostic_parameter_reference_ranges;

CREATE POLICY diagnostic_reference_ranges_insert_scoped
ON clinical.diagnostic_parameter_reference_ranges
FOR INSERT TO authenticated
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

CREATE POLICY diagnostic_reference_ranges_update_scoped
ON clinical.diagnostic_parameter_reference_ranges
FOR UPDATE TO authenticated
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

CREATE POLICY diagnostic_reference_ranges_delete_scoped
ON clinical.diagnostic_parameter_reference_ranges
FOR DELETE TO authenticated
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
);

CREATE INDEX diagnostic_reference_parameter_fk_idx
  ON clinical.diagnostic_parameter_reference_ranges(catalog_parameter_id, organization_id);
CREATE INDEX diagnostic_reference_created_by_fk_idx
  ON clinical.diagnostic_parameter_reference_ranges(created_by);
CREATE INDEX diagnostic_reference_updated_by_fk_idx
  ON clinical.diagnostic_parameter_reference_ranges(updated_by);
