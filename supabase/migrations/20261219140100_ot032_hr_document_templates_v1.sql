-- OT-032: add missing HR document templates to each existing institution.
-- No existing templates or issued documents are modified or deleted.
INSERT INTO documents.document_templates
 (organization_id, document_code, display_name, category, numbering_prefix, enabled, paper_size, orientation, template_config, version)
SELECT o.id, v.code, v.name, 'administrative', v.prefix, true, 'A4', 'portrait',
       jsonb_build_object(
         'module_key','hr','fields',v.fields,
         'show_logo',true,'show_header',true,'show_footer',true,'show_department',true,
         'show_patient',false,'patient_required',false,'show_professional',false,
         'show_signature',true,'requires_signature',false,'requires_professional',false,
         'required_permission','documents.issue.admin','catalog_version',1
       ), 1
FROM core.organizations o
CROSS JOIN (VALUES
 ('HR_DECLARACAO_VINCULO','Declaração de vínculo laboral','RH-DECL',
  '[{"key":"employee","type":"text","label":"Nome completo do trabalhador","required":true},{"key":"position","type":"text","label":"Cargo / função","required":true},{"key":"department","type":"text","label":"Departamento / serviço","required":true},{"key":"employment_type","type":"text","label":"Tipo de vínculo","required":true},{"key":"start_date","type":"date","label":"Data de início","required":true},{"key":"purpose","type":"textarea","label":"Finalidade da declaração","required":true}]'::jsonb),
 ('HR_REGISTO_ASSIDUIDADE','Registo de assiduidade','RH-ASS',
  '[{"key":"employee","type":"text","label":"Nome completo do trabalhador","required":true},{"key":"employee_code","type":"text","label":"Código do trabalhador","required":false},{"key":"period","type":"text","label":"Período de referência","required":true},{"key":"working_days","type":"text","label":"Dias de trabalho previstos","required":true},{"key":"attendance_summary","type":"textarea","label":"Presenças, faltas e atrasos","required":true},{"key":"notes","type":"textarea","label":"Observações","required":false}]'::jsonb),
 ('HR_AVALIACAO_DESEMPENHO','Ficha de avaliação de desempenho','RH-AVD',
  '[{"key":"employee","type":"text","label":"Nome completo do trabalhador","required":true},{"key":"position","type":"text","label":"Cargo / função","required":true},{"key":"period","type":"text","label":"Período avaliado","required":true},{"key":"evaluator","type":"text","label":"Avaliador responsável","required":true},{"key":"objectives","type":"textarea","label":"Objectivos e resultados","required":true},{"key":"strengths","type":"textarea","label":"Pontos fortes","required":false},{"key":"development","type":"textarea","label":"Necessidades de desenvolvimento","required":false},{"key":"overall_result","type":"text","label":"Resultado global","required":true}]'::jsonb),
 ('HR_PEDIDO_FERIAS','Pedido individual de férias e licença','RH-FER',
  '[{"key":"employee","type":"text","label":"Nome completo do trabalhador","required":true},{"key":"employee_code","type":"text","label":"Código do trabalhador","required":false},{"key":"leave_type","type":"text","label":"Tipo de ausência","required":true},{"key":"start_date","type":"date","label":"Data de início","required":true},{"key":"end_date","type":"date","label":"Data de fim","required":true},{"key":"reason","type":"textarea","label":"Motivo / observações","required":false},{"key":"supervisor","type":"text","label":"Responsável pela validação","required":true}]'::jsonb),
 ('HR_PROCESSO_DISCIPLINAR','Registo de ocorrência e processo disciplinar','RH-DIS',
  '[{"key":"employee","type":"text","label":"Nome completo do trabalhador","required":true},{"key":"event_date","type":"date","label":"Data da ocorrência","required":true},{"key":"facts","type":"textarea","label":"Descrição factual da ocorrência","required":true},{"key":"employee_response","type":"textarea","label":"Pronúncia do trabalhador","required":false},{"key":"decision","type":"textarea","label":"Decisão / medidas adoptadas","required":false},{"key":"decision_date","type":"date","label":"Data da decisão","required":false}]'::jsonb),
 ('HR_DECLARACAO_SERVICO','Declaração de serviço prestado','RH-SRV',
  '[{"key":"employee","type":"text","label":"Nome completo do trabalhador","required":true},{"key":"position","type":"text","label":"Cargo / função","required":true},{"key":"department","type":"text","label":"Departamento / serviço","required":true},{"key":"start_date","type":"date","label":"Início de funções","required":true},{"key":"end_date","type":"date","label":"Fim de funções (se aplicável)","required":false},{"key":"statement","type":"textarea","label":"Texto da declaração","required":true}]'::jsonb)
) AS v(code,name,prefix,fields)
WHERE NOT EXISTS (
 SELECT 1 FROM documents.document_templates t
 WHERE t.organization_id=o.id AND t.document_code=v.code
);
