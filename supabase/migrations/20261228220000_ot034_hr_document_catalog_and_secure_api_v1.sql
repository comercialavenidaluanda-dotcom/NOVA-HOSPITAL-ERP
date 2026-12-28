-- OT-034: Expand HR document catalogue and enforce HR-specific access at the API boundary.
-- Additive only: existing templates, issued documents and numbering are preserved.
INSERT INTO documents.document_templates
 (organization_id,document_code,display_name,category,numbering_prefix,enabled,paper_size,orientation,template_config,version)
SELECT o.id,v.code,v.name,'administrative',v.prefix,true,'A4','portrait',
 jsonb_build_object('module_key','hr','fields',v.fields,'show_logo',true,'show_header',true,'show_footer',true,
  'show_department',true,'show_patient',false,'patient_required',false,'show_professional',false,
  'show_signature',true,'requires_signature',false,'requires_professional',false,
  'required_permission','documents.issue.admin','catalog_version',1),1
FROM core.organizations o
CROSS JOIN (VALUES
 ('HR_FICHA_ADMISSAO','Ficha de admissão','RH-ADM','[{"key":"employee","type":"text","label":"Nome completo","required":true},{"key":"bi_number","type":"text","label":"N.º de identificação","required":false},{"key":"position","type":"text","label":"Cargo / função","required":true},{"key":"department","type":"text","label":"Departamento","required":true},{"key":"employment_type","type":"text","label":"Tipo de vínculo","required":true},{"key":"start_date","type":"date","label":"Data de início","required":true},{"key":"work_location","type":"text","label":"Local de trabalho","required":true}]'::jsonb),
 ('HR_CONTRATO_TRABALHO','Contrato de trabalho — minuta administrativa','RH-CTR','[{"key":"employee","type":"text","label":"Nome completo","required":true},{"key":"employer","type":"text","label":"Entidade empregadora","required":true},{"key":"position","type":"text","label":"Cargo / função","required":true},{"key":"employment_type","type":"text","label":"Modalidade contratual","required":true},{"key":"start_date","type":"date","label":"Data de início","required":true},{"key":"duration","type":"text","label":"Duração / termo","required":false},{"key":"work_schedule","type":"text","label":"Horário de trabalho","required":true},{"key":"remuneration_reference","type":"text","label":"Referência remuneratória (sem processamento salarial)","required":false},{"key":"special_conditions","type":"textarea","label":"Condições especiais","required":false}]'::jsonb),
 ('HR_ADENDA_CONTRATUAL','Adenda ao contrato de trabalho','RH-ADN','[{"key":"employee","type":"text","label":"Nome completo","required":true},{"key":"contract_reference","type":"text","label":"Referência do contrato","required":true},{"key":"effective_date","type":"date","label":"Data de produção de efeitos","required":true},{"key":"clauses_changed","type":"textarea","label":"Cláusulas alteradas","required":true},{"key":"reason","type":"textarea","label":"Fundamento da alteração","required":true}]'::jsonb),
 ('HR_CONFIDENCIALIDADE','Termo de confidencialidade','RH-CONF','[{"key":"employee","type":"text","label":"Nome completo","required":true},{"key":"position","type":"text","label":"Cargo / função","required":true},{"key":"scope","type":"textarea","label":"Âmbito da confidencialidade","required":true},{"key":"effective_date","type":"date","label":"Data de entrada em vigor","required":true},{"key":"duration","type":"text","label":"Prazo de vigência","required":false}]'::jsonb),
 ('HR_ENTREGA_EQUIPAMENTO','Termo de entrega e responsabilidade por equipamento','RH-EQP','[{"key":"employee","type":"text","label":"Nome completo","required":true},{"key":"equipment","type":"text","label":"Equipamento entregue","required":true},{"key":"asset_tag","type":"text","label":"N.º patrimonial / série","required":true},{"key":"condition","type":"text","label":"Estado de conservação","required":true},{"key":"delivery_date","type":"date","label":"Data de entrega","required":true},{"key":"return_conditions","type":"textarea","label":"Condições de utilização e devolução","required":true}]'::jsonb),
 ('HR_ALTERACAO_FUNCAO','Comunicação de alteração de função ou departamento','RH-FUN','[{"key":"employee","type":"text","label":"Nome completo","required":true},{"key":"previous_position","type":"text","label":"Função anterior","required":true},{"key":"new_position","type":"text","label":"Nova função","required":true},{"key":"previous_department","type":"text","label":"Departamento anterior","required":false},{"key":"new_department","type":"text","label":"Novo departamento","required":true},{"key":"effective_date","type":"date","label":"Data de efeitos","required":true},{"key":"reason","type":"textarea","label":"Fundamento","required":false}]'::jsonb),
 ('HR_PEDIDO_LICENCA','Pedido de licença ou dispensa','RH-LIC','[{"key":"employee","type":"text","label":"Nome completo","required":true},{"key":"leave_type","type":"text","label":"Tipo de licença / dispensa","required":true},{"key":"start_date","type":"date","label":"Data de início","required":true},{"key":"end_date","type":"date","label":"Data de fim","required":true},{"key":"reason","type":"textarea","label":"Fundamento","required":true},{"key":"supervisor","type":"text","label":"Responsável pela validação","required":true}]'::jsonb),
 ('HR_JUSTIFICACAO_FALTA','Justificação de falta','RH-FAL','[{"key":"employee","type":"text","label":"Nome completo","required":true},{"key":"absence_date","type":"date","label":"Data da falta","required":true},{"key":"absence_period","type":"text","label":"Período / duração","required":true},{"key":"reason","type":"textarea","label":"Motivo da ausência","required":true},{"key":"supporting_document","type":"text","label":"Documento comprovativo (referência)","required":false},{"key":"submission_date","type":"date","label":"Data de apresentação","required":true}]'::jsonb),
 ('HR_HORAS_EXTRA','Autorização de trabalho suplementar','RH-HEX','[{"key":"employee","type":"text","label":"Nome completo","required":true},{"key":"department","type":"text","label":"Departamento","required":true},{"key":"work_date","type":"date","label":"Data prevista","required":true},{"key":"hours","type":"text","label":"Horas previstas","required":true},{"key":"justification","type":"textarea","label":"Justificação operacional","required":true},{"key":"authorizer","type":"text","label":"Responsável autorizador","required":true}]'::jsonb),
 ('HR_NOTIFICACAO_OCORRENCIA','Notificação de ocorrência laboral','RH-NOT','[{"key":"employee","type":"text","label":"Nome completo","required":true},{"key":"event_date","type":"date","label":"Data da ocorrência","required":true},{"key":"facts","type":"textarea","label":"Descrição factual","required":true},{"key":"notification_date","type":"date","label":"Data da notificação","required":true},{"key":"response_deadline","type":"date","label":"Prazo para resposta","required":true}]'::jsonb),
 ('HR_CONVOCATORIA_AUDIENCIA','Convocatória para audiência / audição','RH-AUD','[{"key":"employee","type":"text","label":"Nome completo","required":true},{"key":"case_reference","type":"text","label":"Referência do processo","required":true},{"key":"hearing_date","type":"date","label":"Data da audiência","required":true},{"key":"hearing_time","type":"text","label":"Hora","required":true},{"key":"location","type":"text","label":"Local","required":true},{"key":"subject","type":"textarea","label":"Assunto e factos comunicados","required":true}]'::jsonb),
 ('HR_DECISAO_DISCIPLINAR','Comunicação de decisão disciplinar','RH-DEC','[{"key":"employee","type":"text","label":"Nome completo","required":true},{"key":"case_reference","type":"text","label":"Referência do processo","required":true},{"key":"facts_established","type":"textarea","label":"Factos apurados","required":true},{"key":"employee_response","type":"textarea","label":"Pronúncia do trabalhador","required":false},{"key":"decision","type":"textarea","label":"Decisão fundamentada","required":true},{"key":"effective_date","type":"date","label":"Data de efeitos","required":true}]'::jsonb),
 ('HR_CERTIFICADO_TRABALHO','Certificado de trabalho','RH-CER','[{"key":"employee","type":"text","label":"Nome completo","required":true},{"key":"position","type":"text","label":"Função exercida","required":true},{"key":"start_date","type":"date","label":"Data de início","required":true},{"key":"end_date","type":"date","label":"Data de cessação (se aplicável)","required":false},{"key":"statement","type":"textarea","label":"Declaração / informação certificada","required":true},{"key":"purpose","type":"text","label":"Finalidade","required":true}]'::jsonb),
 ('HR_DECLARACAO_REMUNERACAO','Declaração de remuneração','RH-REM','[{"key":"employee","type":"text","label":"Nome completo","required":true},{"key":"employee_code","type":"text","label":"Código do trabalhador","required":true},{"key":"period","type":"text","label":"Período de referência","required":true},{"key":"gross_remuneration","type":"text","label":"Remuneração ilíquida (Kz)","required":true},{"key":"deductions","type":"text","label":"Descontos (Kz)","required":true},{"key":"net_remuneration","type":"text","label":"Remuneração líquida (Kz)","required":true},{"key":"purpose","type":"text","label":"Finalidade da declaração","required":true}]'::jsonb),
 ('HR_DECLARACAO_ANTIGUIDADE','Declaração de antiguidade','RH-ANT','[{"key":"employee","type":"text","label":"Nome completo","required":true},{"key":"employee_code","type":"text","label":"Código do trabalhador","required":false},{"key":"start_date","type":"date","label":"Data de admissão","required":true},{"key":"seniority_reference_date","type":"date","label":"Data de referência","required":true},{"key":"purpose","type":"text","label":"Finalidade","required":true}]'::jsonb),
 ('HR_PLANO_FORMACAO','Plano individual de formação','RH-FOR','[{"key":"employee","type":"text","label":"Nome completo","required":true},{"key":"training_title","type":"text","label":"Formação prevista","required":true},{"key":"provider","type":"text","label":"Entidade formadora","required":false},{"key":"start_date","type":"date","label":"Data de início","required":true},{"key":"end_date","type":"date","label":"Data de fim","required":true},{"key":"objectives","type":"textarea","label":"Objectivos e competências","required":true},{"key":"approval","type":"text","label":"Responsável pela aprovação","required":true}]'::jsonb),
 ('HR_CERTIFICADO_FORMACAO','Certificado de participação em formação','RH-CF','[{"key":"employee","type":"text","label":"Nome completo","required":true},{"key":"training_title","type":"text","label":"Designação da formação","required":true},{"key":"provider","type":"text","label":"Entidade formadora","required":true},{"key":"hours","type":"text","label":"Carga horária","required":true},{"key":"start_date","type":"date","label":"Data de início","required":true},{"key":"end_date","type":"date","label":"Data de conclusão","required":true},{"key":"result","type":"text","label":"Resultado / aproveitamento","required":false}]'::jsonb),
 ('HR_ACIDENTE_TRABALHO','Participação de acidente de trabalho','RH-ACD','[{"key":"employee","type":"text","label":"Nome completo","required":true},{"key":"event_date","type":"date","label":"Data do acidente","required":true},{"key":"event_location","type":"text","label":"Local do acidente","required":true},{"key":"facts","type":"textarea","label":"Descrição factual do acidente","required":true},{"key":"witnesses","type":"textarea","label":"Testemunhas","required":false},{"key":"immediate_measures","type":"textarea","label":"Medidas imediatas adoptadas","required":true},{"key":"reported_by","type":"text","label":"Responsável pela participação","required":true}]'::jsonb)
) AS v(code,name,prefix,fields)
WHERE NOT EXISTS (SELECT 1 FROM documents.document_templates t WHERE t.organization_id=o.id AND t.document_code=v.code);

CREATE OR REPLACE FUNCTION public.api_get_hr_document_templates(p_organization_id uuid)
RETURNS TABLE(document_code text,display_name text,category text,template_config jsonb,paper_size text,orientation text)
LANGUAGE plpgsql SET search_path=''
AS $$
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTHENTICATION_REQUIRED' USING ERRCODE='28000'; END IF;
 IF NOT core.password_rotation_access_allowed() THEN RAISE EXCEPTION 'PASSWORD_UPDATE_REQUIRED' USING ERRCODE='42501'; END IF;
 IF NOT core.is_org_member(p_organization_id) THEN RAISE EXCEPTION 'ORGANIZATION_ACCESS_DENIED' USING ERRCODE='42501'; END IF;
 IF NOT core.has_org_permission(p_organization_id,'documents.issue.admin') THEN RAISE EXCEPTION 'HR_DOCUMENT_ACCESS_DENIED' USING ERRCODE='42501'; END IF;
 RETURN QUERY SELECT t.document_code,t.display_name,t.category,t.template_config,t.paper_size,t.orientation
 FROM documents.document_templates t WHERE t.organization_id=p_organization_id AND t.enabled
 AND t.document_code LIKE 'HR\_%' ESCAPE '\' AND t.template_config->>'module_key'='hr'
 ORDER BY t.display_name;
END; $$;

CREATE OR REPLACE FUNCTION public.api_issue_hr_document(p_organization_id uuid,p_document_code text,p_content jsonb)
RETURNS jsonb
LANGUAGE plpgsql SET search_path=''
AS $$
DECLARE v_template documents.document_templates%rowtype; v_field jsonb; v_key text;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTHENTICATION_REQUIRED' USING ERRCODE='28000'; END IF;
 IF NOT core.password_rotation_access_allowed() THEN RAISE EXCEPTION 'PASSWORD_UPDATE_REQUIRED' USING ERRCODE='42501'; END IF;
 IF NOT core.is_org_member(p_organization_id) THEN RAISE EXCEPTION 'ORGANIZATION_ACCESS_DENIED' USING ERRCODE='42501'; END IF;
 IF NOT core.has_org_permission(p_organization_id,'documents.issue.admin') THEN RAISE EXCEPTION 'HR_DOCUMENT_ISSUE_DENIED' USING ERRCODE='42501'; END IF;
 IF jsonb_typeof(p_content)<>'object' OR upper(trim(coalesce(p_document_code,''))) NOT LIKE 'HR\_%' ESCAPE '\' THEN
  RAISE EXCEPTION 'INVALID_HR_DOCUMENT_PAYLOAD' USING ERRCODE='22023';
 END IF;
 SELECT * INTO v_template FROM documents.document_templates t
 WHERE t.organization_id=p_organization_id AND t.document_code=upper(trim(p_document_code))
 AND t.enabled AND t.template_config->>'module_key'='hr';
 IF NOT FOUND THEN RAISE EXCEPTION 'HR_TEMPLATE_NOT_FOUND_OR_DISABLED' USING ERRCODE='P0002'; END IF;
 FOR v_field IN SELECT value FROM jsonb_array_elements(coalesce(v_template.template_config->'fields','[]'::jsonb))
 LOOP
  IF coalesce((v_field->>'required')::boolean,false) THEN
   v_key:=v_field->>'key';
   IF nullif(trim(coalesce(p_content->'form_fields'->>v_key,p_content->>v_key,'')),'') IS NULL THEN
    RAISE EXCEPTION 'REQUIRED_HR_FIELD_MISSING: %',coalesce(v_field->>'label',v_key) USING ERRCODE='22023';
   END IF;
  END IF;
 END LOOP;
 RETURN documents.issue_document_internal(p_organization_id,v_template.document_code,NULL,'hr',NULL,p_content);
END; $$;

CREATE OR REPLACE FUNCTION public.api_list_hr_issued_documents(
 p_organization_id uuid,p_from timestamptz DEFAULT NULL,p_to timestamptz DEFAULT NULL,p_limit integer DEFAULT 100)
RETURNS TABLE(id uuid,document_code text,document_number text,document_status text,content_snapshot jsonb,issued_by uuid,issued_at timestamptz)
LANGUAGE plpgsql SET search_path=''
AS $$
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTHENTICATION_REQUIRED' USING ERRCODE='28000'; END IF;
 IF NOT core.password_rotation_access_allowed() THEN RAISE EXCEPTION 'PASSWORD_UPDATE_REQUIRED' USING ERRCODE='42501'; END IF;
 IF NOT core.is_org_member(p_organization_id) THEN RAISE EXCEPTION 'ORGANIZATION_ACCESS_DENIED' USING ERRCODE='42501'; END IF;
 IF NOT core.has_org_permission(p_organization_id,'documents.issue.admin') THEN RAISE EXCEPTION 'HR_DOCUMENT_READ_DENIED' USING ERRCODE='42501'; END IF;
 RETURN QUERY SELECT d.id,d.document_code,d.document_number,d.document_status,d.content_snapshot,d.issued_by,d.issued_at
 FROM documents.issued_documents d
 JOIN documents.document_templates t ON t.id=d.template_id
 WHERE d.organization_id=p_organization_id AND t.template_config->>'module_key'='hr'
 AND d.issued_at>=coalesce(p_from,now()-interval '90 days')
 AND d.issued_at<=coalesce(p_to,now()+interval '1 day')
 ORDER BY d.issued_at DESC LIMIT greatest(1,least(coalesce(p_limit,100),500));
END; $$;

REVOKE ALL ON FUNCTION public.api_get_hr_document_templates(uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.api_issue_hr_document(uuid,text,jsonb) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.api_list_hr_issued_documents(uuid,timestamptz,timestamptz,integer) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.api_get_hr_document_templates(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.api_issue_hr_document(uuid,text,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.api_list_hr_issued_documents(uuid,timestamptz,timestamptz,integer) TO authenticated;

-- Harden the internal issuer: it is not a public/PostgREST entry point.
-- The public API wrappers below perform authentication, organization and permission checks first.
ALTER FUNCTION public.api_issue_document(uuid,text,uuid,text,uuid,jsonb) SECURITY DEFINER;
ALTER FUNCTION public.api_issue_hr_document(uuid,text,jsonb) SECURITY DEFINER;
REVOKE ALL ON FUNCTION documents.issue_document_internal(uuid,text,uuid,text,uuid,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION documents.issue_document_internal(uuid,text,uuid,text,uuid,jsonb) TO service_role;
REVOKE ALL ON FUNCTION public.api_issue_document(uuid,text,uuid,text,uuid,jsonb) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.api_issue_document(uuid,text,uuid,text,uuid,jsonb) TO authenticated;

-- A template-specific permission is mandatory; the broad documents.issue permission
-- must not override a template's explicit permission requirement.
CREATE OR REPLACE FUNCTION public.api_issue_document(
 p_organization_id uuid,p_document_code text,p_patient_id uuid,p_related_resource_type text,p_related_resource_id uuid,p_content jsonb)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_template documents.document_templates%rowtype; v_permission text; v_professional jsonb;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTHENTICATION_REQUIRED' USING ERRCODE='28000'; END IF;
 IF NOT core.password_rotation_access_allowed() THEN RAISE EXCEPTION 'PASSWORD_UPDATE_REQUIRED' USING ERRCODE='42501'; END IF;
 IF p_organization_id IS NULL OR NOT core.is_org_member(p_organization_id) THEN RAISE EXCEPTION 'ORGANIZATION_ACCESS_DENIED' USING ERRCODE='42501'; END IF;
 SELECT * INTO v_template FROM documents.document_templates
 WHERE organization_id=p_organization_id AND document_code=upper(trim(p_document_code));
 IF NOT FOUND OR NOT v_template.enabled THEN RAISE EXCEPTION 'DOCUMENT_TEMPLATE_NOT_FOUND_OR_DISABLED' USING ERRCODE='P0002'; END IF;
 IF v_template.category='financial' THEN RAISE EXCEPTION 'FINANCIAL_DOCUMENT_MUST_USE_FINANCE_FINALIZATION' USING ERRCODE='42501'; END IF;
 v_permission:=nullif(v_template.template_config->>'required_permission','');
 IF v_permission IS NOT NULL THEN
  IF NOT core.has_org_permission(p_organization_id,v_permission) THEN RAISE EXCEPTION 'DOCUMENT_ISSUE_PERMISSION_REQUIRED' USING ERRCODE='42501'; END IF;
 ELSIF NOT core.has_org_permission(p_organization_id,'documents.issue') THEN
  RAISE EXCEPTION 'DOCUMENT_ISSUE_PERMISSION_REQUIRED' USING ERRCODE='42501';
 END IF;
 IF coalesce((v_template.template_config->>'patient_required')::boolean,false) AND p_patient_id IS NULL THEN
  RAISE EXCEPTION 'PATIENT_REQUIRED_FOR_DOCUMENT' USING ERRCODE='22023';
 END IF;
 IF coalesce((v_template.template_config->>'requires_professional')::boolean,false) THEN
  SELECT jsonb_build_object('professional_id',p.id,'professional_name',p.full_name,'professional_code',p.professional_code,'license_number',p.license_number,'department_id',p.department_id)
  INTO v_professional FROM hospital.professionals p
  WHERE p.organization_id=p_organization_id AND p.user_id=auth.uid() AND p.status='active'
  ORDER BY p.created_at DESC LIMIT 1;
  IF v_professional IS NULL THEN RAISE EXCEPTION 'ACTIVE_HOSPITAL_PROFESSIONAL_PROFILE_REQUIRED' USING ERRCODE='42501'; END IF;
  p_content:=p_content || jsonb_build_object('responsible_professional',v_professional,'professional_validation_status','identified');
 END IF;
 RETURN documents.issue_document_internal(p_organization_id,p_document_code,p_patient_id,p_related_resource_type,p_related_resource_id,p_content);
END; $function$;
REVOKE ALL ON FUNCTION documents.issue_document_internal(uuid,text,uuid,text,uuid,jsonb) FROM PUBLIC,anon,authenticated;


-- Restrict PDF attachment for HR records and prevent silent replacement of an archived file.
CREATE OR REPLACE FUNCTION documents.attach_issued_pdf(
 p_organization_id uuid,p_document_id uuid,p_storage_path text,p_size_bytes bigint,p_sha256 text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path='pg_catalog','documents','core','auth'
AS $function$
DECLARE v_issued_by uuid; v_status text; v_template_config jsonb; v_existing_path text;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTHENTICATION_REQUIRED' USING ERRCODE='28000'; END IF;
 IF NOT core.password_rotation_access_allowed() THEN RAISE EXCEPTION 'PASSWORD_UPDATE_REQUIRED' USING ERRCODE='42501'; END IF;
 IF NOT core.is_org_member(p_organization_id) THEN RAISE EXCEPTION 'ORGANIZATION_ACCESS_DENIED' USING ERRCODE='42501'; END IF;
 IF p_storage_path !~ ('^'||p_organization_id::text||'/'||p_document_id::text||'/[^/]+[.]pdf$') THEN
  RAISE EXCEPTION 'INVALID_PDF_STORAGE_PATH' USING ERRCODE='22023';
 END IF;
 IF p_size_bytes IS NULL OR p_size_bytes<1 OR p_size_bytes>20971520 THEN
  RAISE EXCEPTION 'INVALID_PDF_SIZE' USING ERRCODE='22023';
 END IF;
 IF p_sha256 IS NULL OR p_sha256 !~ '^[0-9a-f]{64}$' THEN
  RAISE EXCEPTION 'INVALID_PDF_SHA256' USING ERRCODE='22023';
 END IF;
 SELECT d.issued_by,d.document_status,t.template_config,d.pdf_storage_path
 INTO v_issued_by,v_status,v_template_config,v_existing_path
 FROM documents.issued_documents d
 JOIN documents.document_templates t ON t.id=d.template_id
 WHERE d.id=p_document_id AND d.organization_id=p_organization_id;
 IF NOT FOUND OR v_status IN ('void','voided','cancelled') THEN
  RAISE EXCEPTION 'DOCUMENT_NOT_FOUND_OR_NOT_ATTACHABLE' USING ERRCODE='P0002';
 END IF;
 IF v_existing_path IS NOT NULL THEN
  RAISE EXCEPTION 'PDF_ALREADY_ATTACHED_REPLACEMENT_REQUIRES_SEPARATE_REVIEW' USING ERRCODE='23505';
 END IF;
 IF v_template_config->>'module_key'='hr' THEN
  IF NOT (v_issued_by=auth.uid() OR core.has_org_permission(p_organization_id,'documents.issue.admin')) THEN
   RAISE EXCEPTION 'HR_PDF_ATTACHMENT_PERMISSION_REQUIRED' USING ERRCODE='42501';
  END IF;
 ELSE
  IF NOT (
   v_issued_by=auth.uid()
   OR core.has_org_permission(p_organization_id,'documents.issue')
   OR core.has_org_permission(p_organization_id,'reception.queue.manage')
   OR (nullif(v_template_config->>'required_permission','') IS NOT NULL
       AND core.has_org_permission(p_organization_id,v_template_config->>'required_permission'))
  ) THEN
   RAISE EXCEPTION 'DOCUMENT_PDF_ATTACHMENT_PERMISSION_REQUIRED' USING ERRCODE='42501';
  END IF;
 END IF;
 UPDATE documents.issued_documents d
 SET pdf_storage_path=p_storage_path,pdf_mime_type='application/pdf',
     pdf_size_bytes=p_size_bytes,pdf_sha256=p_sha256,pdf_generated_at=now()
 WHERE d.id=p_document_id AND d.organization_id=p_organization_id
   AND d.pdf_storage_path IS NULL
   AND d.document_status NOT IN ('void','voided','cancelled');
 IF NOT FOUND THEN RAISE EXCEPTION 'PDF_ALREADY_ATTACHED_OR_DOCUMENT_CHANGED' USING ERRCODE='23505'; END IF;
 RETURN true;
END;
$function$;
