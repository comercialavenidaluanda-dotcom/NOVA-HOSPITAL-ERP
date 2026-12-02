-- OT-008: optimise auth.uid() evaluation in selected tenant-scoped RLS policies.
-- This is a semantics-preserving performance change: auth.uid() is evaluated
-- through a scalar subquery so PostgreSQL can build an InitPlan per statement.
-- No tables, rows, grants, roles, or policy predicates are removed.

DO $migration$
DECLARE
  r record;
  v_using text;
  v_check text;
  v_stmt text;
  v_changed integer := 0;
BEGIN
  FOR r IN
    SELECT schemaname, tablename, policyname, cmd, qual, with_check
    FROM pg_policies
    WHERE (schemaname, tablename) IN (
      ('clinical', 'diagnostic_catalog_items'),
      ('hospital', 'inpatient_transfer_document_queue'),
      ('hospital', 'inpatient_transfer_document_receipts'),
      ('hospital', 'nursing_care_events'),
      ('hospital', 'nursing_care_plan_items'),
      ('hospital', 'nursing_care_plans'),
      ('hospital', 'nursing_fluid_balance_entries'),
      ('hospital', 'nursing_mar_double_verifications'),
      ('patient', 'allergies')
    )
      AND (
        coalesce(qual, '') LIKE '%auth.uid()%'
        OR coalesce(with_check, '') LIKE '%auth.uid()%'
      )
  LOOP
    v_using := CASE
      WHEN r.qual IS NULL THEN NULL
      ELSE replace(r.qual, 'auth.uid()', '(select auth.uid())')
    END;
    v_check := CASE
      WHEN r.with_check IS NULL THEN NULL
      ELSE replace(r.with_check, 'auth.uid()', '(select auth.uid())')
    END;

    v_stmt := format(
      'ALTER POLICY %I ON %I.%I',
      r.policyname, r.schemaname, r.tablename
    );

    IF r.cmd IN ('ALL', 'SELECT', 'UPDATE', 'DELETE') AND v_using IS NOT NULL THEN
      v_stmt := v_stmt || format(' USING (%s)', v_using);
    END IF;

    IF r.cmd IN ('ALL', 'INSERT', 'UPDATE') AND v_check IS NOT NULL THEN
      v_stmt := v_stmt || format(' WITH CHECK (%s)', v_check);
    END IF;

    EXECUTE v_stmt;
    v_changed := v_changed + 1;
  END LOOP;

  IF v_changed <> 10 THEN
    RAISE EXCEPTION 'Expected to optimise 10 RLS policies, changed %', v_changed;
  END IF;
END
$migration$;

-- Rollback guidance:
-- Recreate the same 10 policies with auth.uid() in place of
-- (select auth.uid()), preserving each policy's original USING/WITH CHECK
-- predicate. Do not drop or recreate the policies without preserving scope.
