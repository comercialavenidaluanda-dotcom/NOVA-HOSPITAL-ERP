-- OT-014 / OT-015 — RLS expression and SLA policy hardening.
-- Preserve policy semantics while evaluating auth.uid() once per statement.
DO $$
DECLARE
 r record;
 v_sql text;
 v_using text;
 v_check text;
 v_roles text;
BEGIN
 FOR r IN
   SELECT schemaname, tablename, policyname, roles, cmd, qual, with_check
   FROM pg_policies
   WHERE schemaname='hospital'
     AND (tablename LIKE 'maintenance_%' OR tablename LIKE 'it_support_%')
     AND policyname <> 'it_support_sla_manage'
 LOOP
   EXECUTE format('DROP POLICY %I ON %I.%I',r.policyname,r.schemaname,r.tablename);
   v_roles := array_to_string(r.roles, ', ');
   v_using := CASE WHEN r.qual IS NULL THEN NULL
                   ELSE replace(r.qual,'auth.uid()','(select auth.uid())') END;
   v_check := CASE WHEN r.with_check IS NULL THEN NULL
                   ELSE replace(r.with_check,'auth.uid()','(select auth.uid())') END;
   v_sql := format('CREATE POLICY %I ON %I.%I AS PERMISSIVE FOR %s TO %s',
                   r.policyname,r.schemaname,r.tablename,r.cmd,v_roles);
   IF v_using IS NOT NULL THEN
     v_sql := v_sql || format(' USING (%s)',v_using);
   END IF;
   IF v_check IS NOT NULL THEN
     v_sql := v_sql || format(' WITH CHECK (%s)',v_check);
   END IF;
   EXECUTE v_sql;
 END LOOP;
END $$;

-- Separate SLA write policies from SELECT to avoid overlapping permissive policies.
DROP POLICY it_support_sla_manage ON hospital.it_support_sla_policies;
CREATE POLICY it_support_sla_insert ON hospital.it_support_sla_policies
 FOR INSERT TO authenticated
 WITH CHECK (core.has_org_permission(organization_id,'it.support.sla.manage'));
CREATE POLICY it_support_sla_update ON hospital.it_support_sla_policies
 FOR UPDATE TO authenticated
 USING (core.has_org_permission(organization_id,'it.support.sla.manage'))
 WITH CHECK (core.has_org_permission(organization_id,'it.support.sla.manage'));
CREATE POLICY it_support_sla_delete ON hospital.it_support_sla_policies
 FOR DELETE TO authenticated
 USING (core.has_org_permission(organization_id,'it.support.sla.manage'));
