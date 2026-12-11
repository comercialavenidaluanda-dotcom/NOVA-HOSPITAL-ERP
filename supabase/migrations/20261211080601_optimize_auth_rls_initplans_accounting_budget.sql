-- NOVA HOSPITAL ERP
-- Incremental, semantics-preserving RLS performance optimization.
-- Wrap auth.uid() in scalar SELECT so PostgreSQL can evaluate it once per statement.
-- Existing permission predicates and institution scope are preserved.

ALTER POLICY bank_recon_lines_insert ON accounting.bank_reconciliation_lines
  WITH CHECK (core.has_org_permission(organization_id, 'accounting.manage'::text) AND imported_by = (SELECT auth.uid()));

ALTER POLICY cash_movements_insert ON accounting.cash_movements
  WITH CHECK (
    core.is_org_member(organization_id)
    AND core.has_org_permission(organization_id, 'finance.manage'::text)
    AND recorded_by = (SELECT auth.uid())
    AND EXISTS (
      SELECT 1 FROM accounting.cash_sessions s
      WHERE s.organization_id = cash_movements.organization_id
        AND s.id = cash_movements.cash_session_id
        AND s.status = 'open'::text
    )
  );

ALTER POLICY accounting_entries_post_insert ON accounting.entries
  WITH CHECK (
    core.has_org_permission(organization_id, 'accounting.post'::text)
    AND created_by = (SELECT auth.uid())
    AND status = 'draft'::text
  );

ALTER POLICY operational_mapping_insert ON accounting.operational_posting_mappings
  WITH CHECK (
    core.has_org_permission(organization_id, 'accounting.manage'::text)
    AND created_by = (SELECT auth.uid())
  );

ALTER POLICY budget_payment_orders_insert ON budget.payment_orders
  WITH CHECK (
    (core.has_org_permission(organization_id, 'accounting.manage'::text)
      OR core.has_org_permission(organization_id, 'finance.manage'::text))
    AND created_by = (SELECT auth.uid())
  );

ALTER POLICY budget_workflow_events_insert ON budget.workflow_events
  WITH CHECK (
    (core.has_org_permission(organization_id, 'accounting.manage'::text)
      OR core.has_org_permission(organization_id, 'finance.manage'::text))
    AND actor_user_id = (SELECT auth.uid())
  );
