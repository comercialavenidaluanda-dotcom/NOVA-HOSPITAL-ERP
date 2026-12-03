CREATE TABLE clinical.diagnostic_result_alerts (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
 diagnostic_order_id uuid NOT NULL,
 catalog_parameter_id uuid NOT NULL,
 parameter_code text NOT NULL,
 parameter_label text NOT NULL,
 observed_value numeric NOT NULL,
 unit text,
 classification text NOT NULL CHECK (classification IN ('low','high','critical_low','critical_high')),
 reference_low numeric, reference_high numeric, critical_low numeric, critical_high numeric,
 status text NOT NULL DEFAULT 'open' CHECK (status IN ('open','acknowledged','resolved','overridden')),
 acknowledged_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 acknowledged_at timestamptz,
 resolution_note text,
 resolved_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 resolved_at timestamptz,
 override_reason text,
 overridden_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 overridden_at timestamptz,
 last_notified_at timestamptz,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 CONSTRAINT diagnostic_result_alert_order_fk FOREIGN KEY (diagnostic_order_id,organization_id)
  REFERENCES clinical.diagnostic_orders(id,organization_id) ON DELETE RESTRICT,
 CONSTRAINT diagnostic_result_alert_parameter_fk FOREIGN KEY (catalog_parameter_id,organization_id)
  REFERENCES clinical.diagnostic_catalog_parameters(id,organization_id) ON DELETE RESTRICT,
 CONSTRAINT diagnostic_result_alert_unique UNIQUE(diagnostic_order_id,catalog_parameter_id)
);
CREATE TABLE clinical.diagnostic_result_alert_events (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
 alert_id uuid NOT NULL REFERENCES clinical.diagnostic_result_alerts(id) ON DELETE RESTRICT,
 event_type text NOT NULL CHECK (event_type IN ('raised','updated','acknowledged','resolved','overridden','auto_resolved')),
 event_note text,
 actor_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL DEFAULT auth.uid(),
 occurred_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX diagnostic_result_alerts_queue_idx ON clinical.diagnostic_result_alerts(organization_id,status,classification,created_at DESC);
CREATE INDEX diagnostic_result_alert_events_alert_idx ON clinical.diagnostic_result_alert_events(alert_id,occurred_at DESC);
ALTER TABLE clinical.diagnostic_result_alerts ENABLE ROW LEVEL SECURITY;
ALTER TABLE clinical.diagnostic_result_alert_events ENABLE ROW LEVEL SECURITY;
CREATE POLICY diagnostic_result_alerts_read_scoped ON clinical.diagnostic_result_alerts FOR SELECT TO authenticated USING(core.has_org_permission(organization_id,'diagnostics.orders.read'));
CREATE POLICY diagnostic_result_alert_events_read_scoped ON clinical.diagnostic_result_alert_events FOR SELECT TO authenticated USING(core.has_org_permission(organization_id,'diagnostics.orders.read'));
GRANT SELECT ON clinical.diagnostic_result_alerts,clinical.diagnostic_result_alert_events TO authenticated;

CREATE OR REPLACE FUNCTION clinical.evaluate_diagnostic_result_alerts(p_organization_id uuid,p_order_id uuid,p_result_values jsonb)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog','clinical','core','patient'
AS $$
DECLARE
 v_order clinical.diagnostic_orders%ROWTYPE; v_patient patient.records%ROWTYPE; v_param record;
 v_raw jsonb; v_value numeric; v_age_days integer; v_sex text; v_method text;
 v_ref record; v_classification text; v_existing uuid; v_status text; v_count integer:=0;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Autenticação obrigatória.'; END IF;
 SELECT * INTO v_order FROM clinical.diagnostic_orders WHERE id=p_order_id AND organization_id=p_organization_id AND order_type='lab';
 IF NOT FOUND THEN RAISE EXCEPTION 'Pedido laboratorial não encontrado.'; END IF;
 IF NOT (core.has_org_permission(p_organization_id,'diagnostics.orders.manage') OR core.has_org_permission(p_organization_id,'diagnostics.results.validate')) THEN
  RAISE EXCEPTION 'Sem permissão para avaliar resultados laboratoriais.';
 END IF;
 SELECT * INTO v_patient FROM patient.records WHERE id=v_order.patient_id AND organization_id=p_organization_id;
 v_age_days:=CASE WHEN v_patient.birth_date IS NULL THEN NULL ELSE greatest(0,current_date-v_patient.birth_date) END;
 v_sex:=CASE lower(coalesce(v_patient.sex,'')) WHEN 'm' THEN 'male' WHEN 'masculino' THEN 'male' WHEN 'male' THEN 'male'
  WHEN 'f' THEN 'female' WHEN 'feminino' THEN 'female' WHEN 'female' THEN 'female' ELSE 'any' END;
 SELECT method INTO v_method FROM clinical.diagnostic_catalog_items WHERE id=v_order.catalog_item_id AND organization_id=p_organization_id;
 FOR v_param IN SELECT id,parameter_code,label,unit,reference_low,reference_high,critical_low,critical_high
  FROM clinical.diagnostic_catalog_parameters WHERE catalog_item_id=v_order.catalog_item_id AND organization_id=p_organization_id AND active
 LOOP
  v_raw:=p_result_values->v_param.parameter_code;
  IF v_raw IS NULL THEN CONTINUE; END IF;
  BEGIN
   IF jsonb_typeof(v_raw)='object' THEN v_value:=nullif(v_raw->>'value','')::numeric;
   ELSE v_value:=nullif(trim(both '"' from v_raw::text),'')::numeric; END IF;
  EXCEPTION WHEN invalid_text_representation OR numeric_value_out_of_range THEN CONTINUE;
  END;
  IF v_value IS NULL THEN CONTINUE; END IF;
  SELECT rr.reference_low,rr.reference_high,rr.critical_low,rr.critical_high,rr.unit INTO v_ref
  FROM clinical.diagnostic_parameter_reference_ranges rr
  WHERE rr.organization_id=p_organization_id AND rr.catalog_parameter_id=v_param.id AND rr.active
   AND rr.effective_from<=current_date AND (rr.effective_to IS NULL OR rr.effective_to>=current_date)
   AND (rr.age_min_days IS NULL OR (v_age_days IS NOT NULL AND v_age_days>=rr.age_min_days))
   AND (rr.age_max_days IS NULL OR (v_age_days IS NOT NULL AND v_age_days<=rr.age_max_days))
   AND rr.sex_scope IN ('any',v_sex) AND (rr.method IS NULL OR lower(rr.method)=lower(coalesce(v_method,'')))
  ORDER BY (rr.sex_scope<>'any') DESC,(rr.method IS NOT NULL) DESC,
   (rr.age_min_days IS NOT NULL OR rr.age_max_days IS NOT NULL) DESC,rr.effective_from DESC LIMIT 1;
  IF FOUND THEN
   v_classification:=CASE WHEN v_ref.critical_low IS NOT NULL AND v_value<=v_ref.critical_low THEN 'critical_low'
    WHEN v_ref.critical_high IS NOT NULL AND v_value>=v_ref.critical_high THEN 'critical_high'
    WHEN v_ref.reference_low IS NOT NULL AND v_value<v_ref.reference_low THEN 'low'
    WHEN v_ref.reference_high IS NOT NULL AND v_value>v_ref.reference_high THEN 'high' ELSE NULL END;
  ELSE
   v_classification:=CASE WHEN v_param.critical_low IS NOT NULL AND v_value<=v_param.critical_low THEN 'critical_low'
    WHEN v_param.critical_high IS NOT NULL AND v_value>=v_param.critical_high THEN 'critical_high'
    WHEN v_param.reference_low IS NOT NULL AND v_value<v_param.reference_low THEN 'low'
    WHEN v_param.reference_high IS NOT NULL AND v_value>v_param.reference_high THEN 'high' ELSE NULL END;
   v_ref.reference_low:=v_param.reference_low;v_ref.reference_high:=v_param.reference_high;
   v_ref.critical_low:=v_param.critical_low;v_ref.critical_high:=v_param.critical_high;v_ref.unit:=v_param.unit;
  END IF;
  SELECT id,status INTO v_existing,v_status FROM clinical.diagnostic_result_alerts
   WHERE diagnostic_order_id=p_order_id AND catalog_parameter_id=v_param.id;
  IF v_classification IS NULL THEN
   IF v_existing IS NOT NULL AND v_status IN ('open','acknowledged') THEN
    UPDATE clinical.diagnostic_result_alerts SET status='resolved',
     resolution_note='Reavaliação automática: resultado dentro dos limites configurados.',
     resolved_by=auth.uid(),resolved_at=now(),updated_at=now() WHERE id=v_existing;
    INSERT INTO clinical.diagnostic_result_alert_events(organization_id,alert_id,event_type,event_note)
     VALUES(p_organization_id,v_existing,'auto_resolved','Resultado reavaliado dentro dos limites configurados.');
   END IF;
  ELSE
   INSERT INTO clinical.diagnostic_result_alerts(organization_id,diagnostic_order_id,catalog_parameter_id,parameter_code,parameter_label,
    observed_value,unit,classification,reference_low,reference_high,critical_low,critical_high,status,updated_at)
   VALUES(p_organization_id,p_order_id,v_param.id,v_param.parameter_code,v_param.label,v_value,coalesce(v_ref.unit,v_param.unit),
    v_classification,v_ref.reference_low,v_ref.reference_high,v_ref.critical_low,v_ref.critical_high,'open',now())
   ON CONFLICT(diagnostic_order_id,catalog_parameter_id) DO UPDATE SET observed_value=EXCLUDED.observed_value,
    unit=EXCLUDED.unit,classification=EXCLUDED.classification,reference_low=EXCLUDED.reference_low,
    reference_high=EXCLUDED.reference_high,critical_low=EXCLUDED.critical_low,critical_high=EXCLUDED.critical_high,
    status='open',acknowledged_by=NULL,acknowledged_at=NULL,resolution_note=NULL,resolved_by=NULL,resolved_at=NULL,
    override_reason=NULL,overridden_by=NULL,overridden_at=NULL,updated_at=now()
   RETURNING id INTO v_existing;
   INSERT INTO clinical.diagnostic_result_alert_events(organization_id,alert_id,event_type,event_note)
    VALUES(p_organization_id,v_existing,CASE WHEN v_status IS NULL THEN 'raised' ELSE 'updated' END,'Resultado classificado automaticamente: '||v_classification||'.');
   v_count:=v_count+1;
  END IF;
 END LOOP;
 RETURN v_count;
END; $$;
REVOKE ALL ON FUNCTION clinical.evaluate_diagnostic_result_alerts(uuid,uuid,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION clinical.evaluate_diagnostic_result_alerts(uuid,uuid,jsonb) TO authenticated;

CREATE OR REPLACE FUNCTION clinical.guard_diagnostic_order_update()
RETURNS trigger LANGUAGE plpgsql SET search_path TO 'pg_catalog','clinical','core'
AS $function$
begin
 if old.status in ('completed','cancelled') then raise exception 'Pedidos concluídos ou cancelados são imutáveis. Abra um novo pedido para corrigir o registo.'; end if;
 if new.organization_id<>old.organization_id or new.facility_id<>old.facility_id or new.department_id<>old.department_id
 or new.processing_department_id<>old.processing_department_id or new.patient_id<>old.patient_id or new.encounter_id<>old.encounter_id
 or new.order_type<>old.order_type or new.test_name<>old.test_name or new.priority<>old.priority
 or new.clinical_indication is distinct from old.clinical_indication or new.catalog_item_id is distinct from old.catalog_item_id
 or new.requested_by<>old.requested_by or new.requested_at<>old.requested_at then raise exception 'Os dados originais do pedido são imutáveis.'; end if;
 if new.result_values is distinct from old.result_values and old.order_type='lab' then
  perform clinical.evaluate_diagnostic_result_alerts(new.organization_id,new.id,new.result_values);
 end if;
 if new.validated_by is distinct from old.validated_by then
  if new.validated_by is distinct from auth.uid() or not core.has_org_permission(new.organization_id,'diagnostics.results.validate')
  then raise exception 'A validação só pode ser registada pelo profissional autenticado e autorizado.'; end if;
 end if;
 if new.status is distinct from old.status then
  if not ((old.status='requested' and new.status in ('accepted','cancelled')) or (old.status='accepted' and new.status in ('collected','in_progress','cancelled'))
   or (old.status='collected' and new.status in ('in_progress','cancelled')) or (old.status='in_progress' and new.status in ('completed','cancelled')))
  then raise exception 'Transição de estado não permitida: % → %.',old.status,new.status; end if;
  if new.status='accepted' then new.accepted_at=coalesce(new.accepted_at,now()); end if;
  if new.status='collected' then new.collected_at=coalesce(new.collected_at,now()); end if;
  if new.status='in_progress' then new.started_at=coalesce(new.started_at,now()); end if;
  if new.status='completed' then
   if length(btrim(coalesce(new.result_summary,'')))<3 then raise exception 'Registe o resumo do resultado antes de concluir.'; end if;
   if new.validated_by is distinct from auth.uid() or not core.has_org_permission(new.organization_id,'diagnostics.results.validate')
   then raise exception 'A conclusão exige validação por profissional autorizado.'; end if;
   if new.processed_by is null or new.processed_by=auth.uid() then raise exception 'A validação final deve ser realizada por um profissional diferente daquele que registou os resultados.'; end if;
   if new.result_summary is distinct from old.result_summary or new.result_details is distinct from old.result_details or new.result_values is distinct from old.result_values
   then raise exception 'O validador não pode alterar os resultados; devolva o pedido ao profissional responsável para correcção.'; end if;
   if exists(select 1 from clinical.diagnostic_result_alerts a where a.diagnostic_order_id=new.id and a.organization_id=new.organization_id
    and a.classification in ('critical_low','critical_high') and a.status not in ('resolved','overridden'))
   then raise exception 'Existem resultados críticos sem resolução ou excepção clínica auditada. Registe o acompanhamento antes de concluir.'; end if;
   new.validated_at=coalesce(new.validated_at,now());new.completed_at=coalesce(new.completed_at,now());
  end if;
  if new.status='cancelled' then new.cancelled_at=coalesce(new.cancelled_at,now()); end if;
 end if;
 if new.result_values is distinct from old.result_values and not core.has_org_permission(new.organization_id,'diagnostics.orders.manage')
 then raise exception 'Sem permissão para alterar resultados.'; end if;
 new.updated_at=now();new.updated_by=auth.uid();
 if new.status in ('accepted','collected','in_progress','completed','cancelled') then new.processed_by=coalesce(new.processed_by,auth.uid()); end if;
 return new;
end; $function$;

CREATE OR REPLACE FUNCTION clinical.acknowledge_diagnostic_result_alert(p_organization_id uuid,p_alert_id uuid,p_note text DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog','clinical','core'
AS $$
DECLARE v_alert clinical.diagnostic_result_alerts%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT core.has_org_permission(p_organization_id,'diagnostics.results.validate') THEN RAISE EXCEPTION 'Sem permissão para confirmar alertas laboratoriais.'; END IF;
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
 IF auth.uid() IS NULL OR NOT core.has_org_permission(p_organization_id,'diagnostics.results.validate') THEN RAISE EXCEPTION 'Sem permissão para resolver alertas laboratoriais.'; END IF;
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
 IF auth.uid() IS NULL OR NOT core.has_org_permission(p_organization_id,'diagnostics.results.validate') THEN RAISE EXCEPTION 'Sem permissão para autorizar excepções clínicas.'; END IF;
 IF length(btrim(coalesce(p_reason,'')))<12 THEN RAISE EXCEPTION 'A justificação da excepção deve ter pelo menos 12 caracteres.'; END IF;
 UPDATE clinical.diagnostic_result_alerts SET status='overridden',override_reason=btrim(p_reason),overridden_by=auth.uid(),overridden_at=now()
 WHERE id=p_alert_id AND organization_id=p_organization_id AND classification IN ('critical_low','critical_high') AND status IN ('open','acknowledged');
 IF NOT FOUND THEN RAISE EXCEPTION 'Alerta crítico não encontrado ou já encerrado.'; END IF;
 INSERT INTO clinical.diagnostic_result_alert_events(organization_id,alert_id,event_type,event_note)
 SELECT organization_id,id,'overridden',btrim(p_reason) FROM clinical.diagnostic_result_alerts WHERE id=p_alert_id;
END; $$;

REVOKE ALL ON FUNCTION clinical.acknowledge_diagnostic_result_alert(uuid,uuid,text) FROM PUBLIC;
REVOKE ALL ON FUNCTION clinical.resolve_diagnostic_result_alert(uuid,uuid,text) FROM PUBLIC;
REVOKE ALL ON FUNCTION clinical.override_diagnostic_result_alert(uuid,uuid,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION clinical.acknowledge_diagnostic_result_alert(uuid,uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION clinical.resolve_diagnostic_result_alert(uuid,uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION clinical.override_diagnostic_result_alert(uuid,uuid,text) TO authenticated;

DROP POLICY IF EXISTS diagnostic_result_alerts_manage_scoped ON clinical.diagnostic_result_alerts;
REVOKE UPDATE ON clinical.diagnostic_result_alerts FROM authenticated;
