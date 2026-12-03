
CREATE OR REPLACE FUNCTION clinical.can_access_diagnostic_alert(
 p_organization_id uuid,p_alert_id uuid,p_write boolean DEFAULT false
) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path TO 'pg_catalog','clinical','core'
AS $$
 SELECT auth.uid() IS NOT NULL
  AND core.has_org_permission(p_organization_id,CASE WHEN p_write THEN 'diagnostics.results.validate' ELSE 'diagnostics.orders.read' END)
  AND EXISTS (
   SELECT 1 FROM clinical.diagnostic_result_alerts a
   JOIN clinical.diagnostic_orders o ON o.id=a.diagnostic_order_id AND o.organization_id=a.organization_id
   WHERE a.id=p_alert_id AND a.organization_id=p_organization_id
    AND (core.has_org_permission(o.organization_id,'clinical.scope.override')
     OR core.has_facility_department_access(o.organization_id,o.facility_id,o.processing_department_id)
     OR core.has_facility_department_access(o.organization_id,o.facility_id,o.department_id))
  );
$$;
REVOKE ALL ON FUNCTION clinical.can_access_diagnostic_alert(uuid,uuid,boolean) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION clinical.can_access_diagnostic_alert(uuid,uuid,boolean) TO authenticated;
DROP POLICY IF EXISTS diagnostic_result_alerts_read_scoped ON clinical.diagnostic_result_alerts;
CREATE POLICY diagnostic_result_alerts_read_scoped ON clinical.diagnostic_result_alerts
 FOR SELECT TO authenticated USING(clinical.can_access_diagnostic_alert(organization_id,id,false));
DROP POLICY IF EXISTS diagnostic_result_alert_events_read_scoped ON clinical.diagnostic_result_alert_events;
CREATE POLICY diagnostic_result_alert_events_read_scoped ON clinical.diagnostic_result_alert_events
 FOR SELECT TO authenticated USING(EXISTS(
  SELECT 1 FROM clinical.diagnostic_result_alerts a
  WHERE a.id=diagnostic_result_alert_events.alert_id AND a.organization_id=diagnostic_result_alert_events.organization_id
   AND clinical.can_access_diagnostic_alert(a.organization_id,a.id,false)
 ));
CREATE OR REPLACE FUNCTION clinical.acknowledge_diagnostic_result_alert(p_organization_id uuid,p_alert_id uuid,p_note text DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog','clinical','core'
AS $$
DECLARE v_alert clinical.diagnostic_result_alerts%ROWTYPE;
BEGIN
 IF NOT clinical.can_access_diagnostic_alert(p_organization_id,p_alert_id,true) THEN RAISE EXCEPTION 'Sem permissão ou acesso à unidade para confirmar este alerta.'; END IF;
 SELECT * INTO v_alert FROM clinical.diagnostic_result_alerts WHERE id=p_alert_id AND organization_id=p_organization_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Alerta não encontrado.'; END IF;
 IF v_alert.status IN ('resolved','overridden') THEN RAISE EXCEPTION 'Este alerta já foi encerrado.'; END IF;
 UPDATE clinical.diagnostic_result_alerts SET status='acknowledged',acknowledged_by=auth.uid(),acknowledged_at=now(),updated_at=now() WHERE id=p_alert_id;
 INSERT INTO clinical.diagnostic_result_alert_events(organization_id,alert_id,event_type,event_note) VALUES(p_organization_id,p_alert_id,'acknowledged',nullif(btrim(p_note),''));
END; $$;
CREATE OR REPLACE FUNCTION clinical.resolve_diagnostic_result_alert(p_organization_id uuid,p_alert_id uuid,p_note text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog','clinical','core'
AS $$
BEGIN
 IF NOT clinical.can_access_diagnostic_alert(p_organization_id,p_alert_id,true) THEN RAISE EXCEPTION 'Sem permissão ou acesso à unidade para resolver este alerta.'; END IF;
 IF length(btrim(coalesce(p_note,'')))<8 THEN RAISE EXCEPTION 'Descreva a resolução clínica (mínimo 8 caracteres).'; END IF;
 UPDATE clinical.diagnostic_result_alerts SET status='resolved',resolution_note=btrim(p_note),resolved_by=auth.uid(),resolved_at=now(),updated_at=now()
 WHERE id=p_alert_id AND organization_id=p_organization_id AND status IN ('open','acknowledged');
 IF NOT FOUND THEN RAISE EXCEPTION 'Alerta não encontrado ou já encerrado.'; END IF;
 INSERT INTO clinical.diagnostic_result_alert_events(organization_id,alert_id,event_type,event_note)
 SELECT organization_id,id,'resolved',btrim(p_note) FROM clinical.diagnostic_result_alerts WHERE id=p_alert_id;
END; $$;
CREATE OR REPLACE FUNCTION clinical.override_diagnostic_result_alert(p_organization_id uuid,p_alert_id uuid,p_reason text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog','clinical','core'
AS $$
BEGIN
 IF NOT clinical.can_access_diagnostic_alert(p_organization_id,p_alert_id,true) THEN RAISE EXCEPTION 'Sem permissão ou acesso à unidade para autorizar esta excepção.'; END IF;
 IF length(btrim(coalesce(p_reason,'')))<12 THEN RAISE EXCEPTION 'A justificação da excepção deve ter pelo menos 12 caracteres.'; END IF;
 UPDATE clinical.diagnostic_result_alerts SET status='overridden',override_reason=btrim(p_reason),overridden_by=auth.uid(),overridden_at=now(),updated_at=now()
 WHERE id=p_alert_id AND organization_id=p_organization_id AND classification IN ('critical_low','critical_high') AND status IN ('open','acknowledged');
 IF NOT FOUND THEN RAISE EXCEPTION 'Alerta crítico não encontrado ou já encerrado.'; END IF;
 INSERT INTO clinical.diagnostic_result_alert_events(organization_id,alert_id,event_type,event_note)
 SELECT organization_id,id,'overridden',btrim(p_reason) FROM clinical.diagnostic_result_alerts WHERE id=p_alert_id;
END; $$;
