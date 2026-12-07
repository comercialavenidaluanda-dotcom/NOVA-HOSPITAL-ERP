
-- NOVA HOSPITAL ERP: institutional document catalogue and role-scoped issuance
create schema if not exists documents;

insert into core.permissions(permission_code,description,domain)
values
 ('documents.issue.reception','Emitir formulários administrativos da recepção','documents'),
 ('documents.issue.clinical','Emitir documentos clínicos médicos','documents'),
 ('documents.issue.nursing','Emitir documentos de enfermagem','documents'),
 ('documents.issue.diagnostics','Emitir documentos de laboratório e imagiologia','documents'),
 ('documents.issue.pharmacy','Emitir documentos de farmácia','documents'),
 ('documents.issue.psychology','Emitir documentos de psicologia','documents'),
 ('documents.issue.surgery','Emitir documentos de bloco operatório','documents'),
 ('documents.issue.finance','Emitir documentos financeiros não fiscais','documents'),
 ('documents.issue.admin','Emitir documentos administrativos e de gestão','documents')
on conflict(permission_code) do update set description=excluded.description,domain=excluded.domain;

-- Role assignments are limited to existing matching institutional roles.
insert into core.role_permissions(role_id,permission_id)
select r.id,p.id
from core.roles r
join core.permissions p on p.permission_code = case
 when r.role_key in ('receptionist','psychology_receptionist') then 'documents.issue.reception'
 when r.role_key in ('physician') then 'documents.issue.clinical'
 when r.role_key in ('nurse') then 'documents.issue.nursing'
 when r.role_key in ('diagnostic_technician') then 'documents.issue.diagnostics'
 when r.role_key in ('pharmacist') then 'documents.issue.pharmacy'
 when r.role_key in ('psychologist','psychology_manager','behavioral_therapist','early_interventionist','occupational_therapist','psychopedagogue','speech_therapist') then 'documents.issue.psychology'
 when r.role_key in ('hospital_admin','institution_admin','group_owner') then 'documents.issue.admin'
 else null end
where r.status='active'
on conflict(role_id,permission_id) do nothing;

create or replace function documents.seed_hospital_document_catalog(p_organization_id uuid)
returns integer
language plpgsql
security definer
set search_path=''
as $$
declare v_count integer;
begin
 if p_organization_id is null then raise exception 'INVALID_ORGANIZATION'; end if;
 with catalog(document_code,display_name,category,prefix,module_key,permission_code,reception_enabled,patient_required,requires_professional,requires_signature,fields) as (
 values
 ('FICHA_CADASTRO_PACIENTE','Ficha de cadastro do paciente','administrative','PAC','reception','documents.issue.reception',true,true,false,false,'[{"key":"identification","label":"Identificação e dados pessoais","type":"textarea","required":true},{"key":"contacts","label":"Contactos e morada","type":"textarea"},{"key":"guardian","label":"Responsável / acompanhante","type":"textarea"}]'::jsonb),
 ('FICHA_ADMISSAO','Ficha de admissão hospitalar','administrative','ADM','reception','documents.issue.reception',true,true,false,false,'[{"key":"admission_reason","label":"Motivo da admissão","type":"textarea","required":true},{"key":"destination","label":"Unidade / serviço de destino","type":"text","required":true}]'::jsonb),
 ('COMPROVATIVO_MARCACAO','Comprovativo de marcação','administrative','MAR','reception','documents.issue.reception',true,true,false,false,'[{"key":"appointment_date","label":"Data e hora da marcação","type":"text","required":true},{"key":"service","label":"Serviço / profissional","type":"text"}]'::jsonb),
 ('FICHA_ATUALIZACAO_DADOS','Ficha de actualização de dados','administrative','ATD','reception','documents.issue.reception',true,true,false,false,'[{"key":"updated_fields","label":"Dados actualizados","type":"textarea","required":true}]'::jsonb),
 ('TERMO_RESPONSABILIDADE_ADMIN','Termo de responsabilidade administrativa','administrative','TRA','reception','documents.issue.reception',true,true,false,true,'[{"key":"responsible_name","label":"Nome do responsável","type":"text","required":true},{"key":"terms","label":"Termos e condições","type":"textarea","required":true}]'::jsonb),
 ('DECLARACAO_PRESENCA','Declaração de presença','administrative','DPR','reception','documents.issue.reception',true,true,false,false,'[{"key":"attendance_date","label":"Data de presença","type":"date","required":true},{"key":"attendance_period","label":"Período / horário","type":"text"}]'::jsonb),
 ('DECLARACAO_ACOMPANHANTE','Declaração de acompanhante','administrative','DAC','reception','documents.issue.reception',true,true,false,false,'[{"key":"companion_name","label":"Nome do acompanhante","type":"text","required":true},{"key":"relationship","label":"Parentesco / relação","type":"text"},{"key":"attendance_date","label":"Data","type":"date","required":true}]'::jsonb),
 ('GUIA_ENCAMINHAMENTO','Guia de encaminhamento para consulta','transfer','GEC','reception','documents.issue.reception',true,true,false,false,'[{"key":"destination","label":"Serviço de destino","type":"text","required":true},{"key":"reason","label":"Motivo do encaminhamento","type":"textarea","required":true}]'::jsonb),
 ('FICHA_ABERTURA_PROCESSO','Ficha de abertura do processo clínico','administrative','FAP','reception','documents.issue.reception',true,true,false,false,'[{"key":"record_number","label":"Número do processo","type":"text"},{"key":"notes","label":"Observações de abertura","type":"textarea"}]'::jsonb),
 ('FICHA_CONSULTA_MEDICA','Ficha de consulta médica','clinical','FCM','clinical','documents.issue.clinical',false,true,true,true,'[{"key":"chief_complaint","label":"Queixa principal","type":"textarea","required":true},{"key":"history","label":"História clínica / anamnese","type":"textarea"},{"key":"exam","label":"Exame físico","type":"textarea"},{"key":"diagnosis","label":"Diagnóstico / hipótese","type":"textarea","required":true},{"key":"plan","label":"Plano terapêutico","type":"textarea"}]'::jsonb),
 ('ANAMNESE_CLINICA','Anamnese e história clínica','clinical','ANC','clinical','documents.issue.clinical',false,true,true,true,'[{"key":"medical_history","label":"Antecedentes médicos","type":"textarea"},{"key":"medication_history","label":"Medicação actual","type":"textarea"},{"key":"allergies","label":"Alergias","type":"textarea"},{"key":"family_history","label":"Antecedentes familiares","type":"textarea"}]'::jsonb),
 ('EXAME_FISICO','Ficha de exame físico','clinical','EXF','clinical','documents.issue.clinical',false,true,true,true,'[{"key":"general_state","label":"Estado geral","type":"textarea"},{"key":"systems_exam","label":"Exame por sistemas","type":"textarea"},{"key":"findings","label":"Achados","type":"textarea"}]'::jsonb),
 ('REGISTO_SINAIS_VITAIS','Registo de sinais vitais','clinical','RSV','nursing','documents.issue.nursing',false,true,true,true,'[{"key":"blood_pressure","label":"Pressão arterial","type":"text"},{"key":"heart_rate","label":"Frequência cardíaca","type":"text"},{"key":"temperature","label":"Temperatura","type":"text"},{"key":"respiratory_rate","label":"Frequência respiratória","type":"text"},{"key":"spo2","label":"SpO₂","type":"text"},{"key":"weight","label":"Peso","type":"text"}]'::jsonb),
 ('FICHA_DIAGNOSTICO','Ficha de diagnóstico','clinical','FDI','clinical','documents.issue.clinical',false,true,true,true,'[{"key":"diagnosis","label":"Diagnóstico","type":"textarea","required":true},{"key":"code","label":"Código / classificação","type":"text"},{"key":"evidence","label":"Fundamentação clínica","type":"textarea"}]'::jsonb),
 ('PLANO_TERAPEUTICO','Plano terapêutico','clinical','PLT','clinical','documents.issue.clinical',false,true,true,true,'[{"key":"objectives","label":"Objectivos terapêuticos","type":"textarea","required":true},{"key":"interventions","label":"Intervenções","type":"textarea","required":true},{"key":"review_date","label":"Data de revisão","type":"date"}]'::jsonb),
 ('PRESCRICAO_MEDICA','Prescrição médica','clinical','PME','clinical','documents.issue.clinical',false,true,true,true,'[{"key":"medications","label":"Medicamentos, dose e posologia","type":"textarea","required":true},{"key":"instructions","label":"Instruções","type":"textarea"}]'::jsonb),
 ('REQUISICAO_EXAMES','Requisição de exames complementares','clinical','REC','clinical','documents.issue.clinical',false,true,true,true,'[{"key":"exams","label":"Exames solicitados","type":"textarea","required":true},{"key":"clinical_reason","label":"Justificação clínica","type":"textarea"}]'::jsonb),
 ('RELATORIO_CLINICO','Relatório clínico','report','RCL','clinical','documents.issue.clinical',false,true,true,true,'[{"key":"clinical_summary","label":"Resumo clínico","type":"textarea","required":true},{"key":"findings","label":"Achados e conclusão","type":"textarea","required":true}]'::jsonb),
 ('ATESTADO_MEDICO','Atestado médico','clinical','ATM','clinical','documents.issue.clinical',false,true,true,true,'[{"key":"medical_statement","label":"Declaração clínica","type":"textarea","required":true},{"key":"valid_from","label":"Válido desde","type":"date"},{"key":"valid_until","label":"Válido até","type":"date"}]'::jsonb),
 ('DECLARACAO_MEDICA','Declaração médica','clinical','DME','clinical','documents.issue.clinical',false,true,true,true,'[{"key":"statement","label":"Declaração","type":"textarea","required":true}]'::jsonb),
 ('NOTA_EVOLUCAO','Nota de evolução clínica','clinical','NEC','clinical','documents.issue.clinical',false,true,true,true,'[{"key":"evolution","label":"Evolução clínica","type":"textarea","required":true},{"key":"plan","label":"Plano","type":"textarea"}]'::jsonb),
 ('REFERENCIACAO_MEDICA','Referência médica','transfer','REF','clinical','documents.issue.clinical',false,true,true,true,'[{"key":"destination","label":"Unidade / especialidade de destino","type":"text","required":true},{"key":"reason","label":"Motivo e resumo clínico","type":"textarea","required":true}]'::jsonb),
 ('PARECER_MEDICO','Parecer médico','report','PAR','clinical','documents.issue.clinical',false,true,true,true,'[{"key":"question","label":"Questão clínica","type":"textarea"},{"key":"opinion","label":"Parecer e fundamentação","type":"textarea","required":true}]'::jsonb),
 ('FICHA_TRIAGEM','Ficha de triagem','clinical','TRI','nursing','documents.issue.nursing',false,true,true,true,'[{"key":"triage_level","label":"Classificação de risco","type":"select","options":["Vermelho","Laranja","Amarelo","Verde","Azul"],"required":true},{"key":"chief_complaint","label":"Queixa principal","type":"textarea","required":true},{"key":"vitals","label":"Sinais vitais","type":"textarea"},{"key":"observations","label":"Observações clínicas","type":"textarea"}]'::jsonb),
 ('FICHA_URGENCIA','Ficha de atendimento de urgência','clinical','URG','clinical','documents.issue.clinical',false,true,true,true,'[{"key":"arrival_time","label":"Hora de entrada","type":"text"},{"key":"assessment","label":"Avaliação inicial","type":"textarea","required":true},{"key":"interventions","label":"Intervenções","type":"textarea"}]'::jsonb),
 ('FOLHA_OBSERVACAO','Folha de observação','clinical','OBS','nursing','documents.issue.nursing',false,true,true,true,'[{"key":"observations","label":"Observações seriadas","type":"textarea","required":true},{"key":"vitals","label":"Sinais vitais","type":"textarea"}]'::jsonb),
 ('FICHA_ESTABILIZACAO','Ficha de estabilização','clinical','EST','clinical','documents.issue.clinical',false,true,true,true,'[{"key":"condition","label":"Estado inicial","type":"textarea"},{"key":"measures","label":"Medidas de estabilização","type":"textarea","required":true},{"key":"outcome","label":"Resultado","type":"textarea"}]'::jsonb),
 ('RELATORIO_URGENCIA','Relatório de atendimento de urgência','report','RUR','clinical','documents.issue.clinical',false,true,true,true,'[{"key":"summary","label":"Resumo do atendimento","type":"textarea","required":true},{"key":"disposition","label":"Destino / decisão","type":"textarea"}]'::jsonb),
 ('GUIA_INTERNAMENTO','Guia de internamento','administrative','GIN','inpatient','documents.issue.admin',false,true,true,true,'[{"key":"admission_reason","label":"Motivo do internamento","type":"textarea","required":true},{"key":"ward","label":"Enfermaria / cama","type":"text"}]'::jsonb),
 ('FICHA_ADMISSAO_ENFERMARIA','Ficha de admissão na enfermaria','clinical','FAE','inpatient','documents.issue.nursing',false,true,true,true,'[{"key":"initial_assessment","label":"Avaliação inicial","type":"textarea","required":true},{"key":"care_needs","label":"Necessidades de cuidados","type":"textarea"}]'::jsonb),
 ('CONSENTIMENTO_INTERNAMENTO','Consentimento para internamento','clinical','CIN','inpatient','documents.issue.clinical',false,true,true,true,'[{"key":"procedure","label":"Procedimento / internamento explicado","type":"textarea","required":true},{"key":"risks","label":"Riscos e alternativas","type":"textarea"},{"key":"consenting_person","label":"Paciente / representante","type":"text","required":true}]'::jsonb),
 ('DIARIO_CLINICO','Diário clínico','clinical','DIC','inpatient','documents.issue.clinical',false,true,true,true,'[{"key":"daily_note","label":"Registo diário","type":"textarea","required":true},{"key":"plan","label":"Plano clínico","type":"textarea"}]'::jsonb),
 ('FOLHA_ENFERMAGEM','Folha de enfermagem','clinical','FEN','nursing','documents.issue.nursing',false,true,true,true,'[{"key":"nursing_notes","label":"Notas de enfermagem","type":"textarea","required":true},{"key":"care","label":"Cuidados prestados","type":"textarea"}]'::jsonb),
 ('BALANCO_HIDRICO','Balanço hídrico','clinical','BHI','nursing','documents.issue.nursing',false,true,true,true,'[{"key":"intake","label":"Entradas de líquidos","type":"textarea"},{"key":"output","label":"Saídas de líquidos","type":"textarea"},{"key":"balance","label":"Balanço final","type":"text"}]'::jsonb),
 ('ADMINISTRACAO_MEDICAMENTOS','Folha de administração de medicamentos','clinical','FAM','nursing','documents.issue.nursing',false,true,true,true,'[{"key":"medications","label":"Medicamento, dose, via e hora","type":"textarea","required":true},{"key":"administered_by","label":"Responsável pela administração","type":"text"}]'::jsonb),
 ('TRANSFERENCIA_CAMA','Pedido de transferência de cama','transfer','TCM','inpatient','documents.issue.nursing',false,true,true,true,'[{"key":"from_bed","label":"Cama de origem","type":"text"},{"key":"to_bed","label":"Cama de destino","type":"text","required":true},{"key":"reason","label":"Motivo","type":"textarea","required":true}]'::jsonb),
 ('RELATORIO_ALTA','Relatório de alta hospitalar','report','RAH','inpatient','documents.issue.clinical',false,true,true,true,'[{"key":"admission_summary","label":"Resumo do internamento","type":"textarea","required":true},{"key":"diagnosis","label":"Diagnóstico de alta","type":"textarea","required":true},{"key":"treatment","label":"Tratamento realizado","type":"textarea"},{"key":"recommendations","label":"Recomendações e seguimento","type":"textarea"}]'::jsonb),
 ('ALTA_PEDIDO','Termo de alta a pedido','clinical','TAP','inpatient','documents.issue.clinical',false,true,true,true,'[{"key":"requester","label":"Pessoa que solicita","type":"text","required":true},{"key":"explanation","label":"Esclarecimento de riscos","type":"textarea","required":true},{"key":"decision","label":"Decisão e registo clínico","type":"textarea"}]'::jsonb),
 ('PROCESSO_ENFERMAGEM','Processo de enfermagem','clinical','PEN','nursing','documents.issue.nursing',false,true,true,true,'[{"key":"assessment","label":"Avaliação de enfermagem","type":"textarea","required":true},{"key":"diagnoses","label":"Diagnósticos de enfermagem","type":"textarea"},{"key":"plan","label":"Plano de cuidados","type":"textarea"}]'::jsonb),
 ('PLANO_CUIDADOS','Plano de cuidados de enfermagem','clinical','PCU','nursing','documents.issue.nursing',false,true,true,true,'[{"key":"goals","label":"Objectivos","type":"textarea","required":true},{"key":"interventions","label":"Intervenções e frequência","type":"textarea","required":true}]'::jsonb),
 ('CURATIVOS_PROCEDIMENTOS','Registo de feridas e curativos','clinical','RFC','nursing','documents.issue.nursing',false,true,true,true,'[{"key":"wound_assessment","label":"Avaliação da ferida","type":"textarea","required":true},{"key":"procedure","label":"Procedimento / material","type":"textarea"},{"key":"followup","label":"Seguimento","type":"textarea"}]'::jsonb),
 ('PASSAGEM_TURNO','Relatório de passagem de turno','report','PTU','nursing','documents.issue.nursing',false,false,true,true,'[{"key":"shift","label":"Turno","type":"text","required":true},{"key":"handover","label":"Resumo e pendências","type":"textarea","required":true}]'::jsonb),
 ('REQUISICAO_ANALISES','Requisição de análises clínicas','clinical','RAN','laboratory','documents.issue.diagnostics',false,true,true,true,'[{"key":"tests","label":"Análises solicitadas","type":"textarea","required":true},{"key":"sample_type","label":"Tipo de amostra","type":"text"},{"key":"clinical_context","label":"Contexto clínico","type":"textarea"}]'::jsonb),
 ('COLHEITA_AMOSTRAS','Ficha de colheita de amostras','clinical','FCA','laboratory','documents.issue.diagnostics',false,true,true,true,'[{"key":"sample_id","label":"Identificador da amostra","type":"text","required":true},{"key":"sample_type","label":"Tipo de amostra","type":"text","required":true},{"key":"collected_at","label":"Data / hora","type":"text"}]'::jsonb),
 ('RESULTADO_LABORATORIO','Boletim de resultados laboratoriais','report','BRL','laboratory','documents.issue.diagnostics',false,true,true,true,'[{"key":"results","label":"Resultados e unidades","type":"textarea","required":true},{"key":"interpretation","label":"Interpretação / observações","type":"textarea"}]'::jsonb),
 ('RESULTADO_CRITICO','Registo de resultados críticos','clinical','RCR','laboratory','documents.issue.diagnostics',false,true,true,true,'[{"key":"critical_result","label":"Resultado crítico","type":"textarea","required":true},{"key":"notified_to","label":"Profissional notificado","type":"text","required":true},{"key":"notified_at","label":"Data / hora da notificação","type":"text"}]'::jsonb),
 ('REQUISICAO_IMAGIOLOGIA','Requisição de imagiologia','clinical','RIM','imaging','documents.issue.diagnostics',false,true,true,true,'[{"key":"exam_type","label":"Exame solicitado","type":"text","required":true},{"key":"clinical_question","label":"Questão clínica","type":"textarea","required":true},{"key":"preparation","label":"Preparação do paciente","type":"textarea"}]'::jsonb),
 ('RELATORIO_RADIOLOGICO','Relatório radiológico','report','RRA','imaging','documents.issue.diagnostics',false,true,true,true,'[{"key":"technique","label":"Técnica","type":"textarea"},{"key":"findings","label":"Achados","type":"textarea","required":true},{"key":"conclusion","label":"Conclusão","type":"textarea","required":true}]'::jsonb),
 ('RECEITA_MEDICA','Receita médica','clinical','RMD','pharmacy','documents.issue.clinical',false,true,true,true,'[{"key":"prescription","label":"Medicamentos e posologia","type":"textarea","required":true},{"key":"instructions","label":"Instruções","type":"textarea"}]'::jsonb),
 ('REQUISICAO_MEDICAMENTOS','Requisição interna de medicamentos','administrative','RME','pharmacy','documents.issue.pharmacy',false,true,true,true,'[{"key":"items","label":"Medicamentos, quantidades e doses","type":"textarea","required":true},{"key":"purpose","label":"Finalidade","type":"textarea"}]'::jsonb),
 ('DISPENSA_MEDICAMENTOS','Guia de dispensa de medicamentos','administrative','GDM','pharmacy','documents.issue.pharmacy',false,true,true,true,'[{"key":"items","label":"Medicamentos dispensados","type":"textarea","required":true},{"key":"dispensed_by","label":"Farmacêutico responsável","type":"text"}]'::jsonb),
 ('DEVOLUCAO_FARMACIA','Ficha de devolução à farmácia','administrative','FDF','pharmacy','documents.issue.pharmacy',false,true,true,true,'[{"key":"items","label":"Medicamentos e quantidades devolvidas","type":"textarea","required":true},{"key":"reason","label":"Motivo","type":"textarea"}]'::jsonb),
 ('AVALIACAO_PRE_OPERATORIA','Ficha de avaliação pré-operatória','clinical','APO','surgery','documents.issue.surgery',false,true,true,true,'[{"key":"assessment","label":"Avaliação pré-operatória","type":"textarea","required":true},{"key":"risk","label":"Risco anestésico","type":"text"},{"key":"clearance","label":"Parecer","type":"textarea"}]'::jsonb),
 ('CONSENTIMENTO_CIRURGICO','Consentimento informado cirúrgico','clinical','CIC','surgery','documents.issue.surgery',false,true,true,true,'[{"key":"procedure","label":"Cirurgia proposta","type":"textarea","required":true},{"key":"risks","label":"Riscos e alternativas","type":"textarea","required":true},{"key":"consenting_person","label":"Paciente / representante","type":"text","required":true}]'::jsonb),
 ('CHECKLIST_CIRURGIA','Lista de verificação de segurança cirúrgica','clinical','LVC','surgery','documents.issue.surgery',false,true,true,true,'[{"key":"before","label":"Antes da anestesia","type":"textarea"},{"key":"before_incision","label":"Antes da incisão","type":"textarea"},{"key":"before_exit","label":"Antes de sair da sala","type":"textarea"}]'::jsonb),
 ('FICHA_ANESTESICA','Ficha anestésica','clinical','FAN','surgery','documents.issue.surgery',false,true,true,true,'[{"key":"anesthesia","label":"Técnica anestésica","type":"textarea","required":true},{"key":"monitoring","label":"Monitorização","type":"textarea"},{"key":"events","label":"Eventos / intercorrências","type":"textarea"}]'::jsonb),
 ('RELATORIO_OPERATORIO','Relatório operatório','report','ROP','surgery','documents.issue.surgery',false,true,true,true,'[{"key":"procedure","label":"Procedimento realizado","type":"textarea","required":true},{"key":"findings","label":"Achados","type":"textarea"},{"key":"team","label":"Equipa cirúrgica","type":"textarea"},{"key":"outcome","label":"Resultado","type":"textarea"}]'::jsonb),
 ('FICHA_RECUPERACAO','Ficha de recuperação pós-anestésica','clinical','FRP','surgery','documents.issue.nursing',false,true,true,true,'[{"key":"recovery","label":"Avaliação de recuperação","type":"textarea","required":true},{"key":"vitals","label":"Sinais vitais","type":"textarea"},{"key":"disposition","label":"Destino","type":"text"}]'::jsonb),
 ('FICHA_PRENATAL','Ficha pré-natal','clinical','FPN','maternity','documents.issue.clinical',false,true,true,true,'[{"key":"gestational_age","label":"Idade gestacional","type":"text"},{"key":"obstetric_history","label":"História obstétrica","type":"textarea"},{"key":"assessment","label":"Avaliação e plano","type":"textarea"}]'::jsonb),
 ('PARTOGRAMA','Partograma','clinical','PAR','maternity','documents.issue.nursing',false,true,true,true,'[{"key":"labor_progress","label":"Evolução do trabalho de parto","type":"textarea","required":true},{"key":"maternal_fetal","label":"Avaliação materno-fetal","type":"textarea"}]'::jsonb),
 ('RELATORIO_PARTO','Relatório de parto','report','RDP','maternity','documents.issue.clinical',false,true,true,true,'[{"key":"delivery_type","label":"Tipo de parto","type":"text","required":true},{"key":"delivery_summary","label":"Descrição do parto","type":"textarea","required":true},{"key":"complications","label":"Intercorrências","type":"textarea"}]'::jsonb),
 ('AVALIACAO_NEONATAL','Ficha de avaliação neonatal','clinical','ANE','maternity','documents.issue.clinical',false,true,true,true,'[{"key":"newborn_assessment","label":"Avaliação do recém-nascido","type":"textarea","required":true},{"key":"apgar","label":"Apgar","type":"text"},{"key":"weight","label":"Peso","type":"text"}]'::jsonb),
 ('FICHA_VACINACAO','Ficha de vacinação','clinical','VAC','maternity','documents.issue.nursing',false,true,true,true,'[{"key":"vaccine","label":"Vacina","type":"text","required":true},{"key":"dose","label":"Dose / lote","type":"text"},{"key":"date","label":"Data","type":"date"}]'::jsonb),
 ('AVALIACAO_PSICOLOGICA','Ficha de avaliação psicológica','clinical','APS','psychology','documents.issue.psychology',false,true,true,true,'[{"key":"reason","label":"Motivo da avaliação","type":"textarea","required":true},{"key":"methods","label":"Métodos / instrumentos","type":"textarea"},{"key":"findings","label":"Resultados","type":"textarea","required":true}]'::jsonb),
 ('ANAMNESE_PSICOLOGICA','Anamnese psicológica','clinical','ANP','psychology','documents.issue.psychology',false,true,true,true,'[{"key":"history","label":"História psicossocial","type":"textarea","required":true},{"key":"development","label":"Desenvolvimento / contexto","type":"textarea"},{"key":"observations","label":"Observações","type":"textarea"}]'::jsonb),
 ('PLANO_INTERVENCAO','Plano de intervenção psicológica','clinical','PIP','psychology','documents.issue.psychology',false,true,true,true,'[{"key":"goals","label":"Objectivos","type":"textarea","required":true},{"key":"strategies","label":"Estratégias","type":"textarea","required":true},{"key":"review","label":"Revisão","type":"date"}]'::jsonb),
 ('RELATORIO_PSICOLOGICO','Relatório de avaliação psicológica','report','RPS','psychology','documents.issue.psychology',false,true,true,true,'[{"key":"assessment","label":"Avaliação","type":"textarea","required":true},{"key":"results","label":"Resultados","type":"textarea"},{"key":"recommendations","label":"Recomendações","type":"textarea"}]'::jsonb),
 ('REGISTO_SESSAO','Registo de sessão psicológica','clinical','RSP','psychology','documents.issue.psychology',false,true,true,true,'[{"key":"session_date","label":"Data da sessão","type":"date"},{"key":"session_summary","label":"Resumo da sessão","type":"textarea","required":true},{"key":"next_steps","label":"Próximos passos","type":"textarea"}]'::jsonb),
 ('FACTURA','Factura','financial','FT','finance','documents.issue.finance',false,true,false,false,'[{"key":"items","label":"Itens, quantidades e preços","type":"textarea","required":true},{"key":"customer_nif","label":"NIF do adquirente","type":"text"}]'::jsonb),
 ('FACTURA_RECIBO','Factura-recibo','financial','FR','finance','documents.issue.finance',false,true,false,false,'[{"key":"items","label":"Itens, quantidades e preços","type":"textarea","required":true},{"key":"payment_method","label":"Meio de pagamento","type":"text"}]'::jsonb),
 ('RECIBO_PAGAMENTO','Recibo de pagamento','financial','REC','finance','documents.issue.finance',false,true,false,false,'[{"key":"amount","label":"Valor pago","type":"text","required":true},{"key":"payment_method","label":"Meio de pagamento","type":"text","required":true},{"key":"reference","label":"Referência de pagamento","type":"text"}]'::jsonb),
 ('NOTA_CREDITO','Nota de crédito','financial','NC','finance','documents.issue.finance',false,true,false,false,'[{"key":"original_document","label":"Documento original","type":"text","required":true},{"key":"reason","label":"Motivo","type":"textarea","required":true}]'::jsonb),
 ('NOTA_DEBITO','Nota de débito','financial','ND','finance','documents.issue.finance',false,true,false,false,'[{"key":"original_document","label":"Documento original","type":"text"},{"key":"reason","label":"Motivo","type":"textarea","required":true}]'::jsonb),
 ('ORCAMENTO_SERVICOS','Orçamento de serviços','administrative','ORC','finance','documents.issue.finance',false,true,false,false,'[{"key":"items","label":"Serviços, quantidades e valores","type":"textarea","required":true},{"key":"valid_until","label":"Validade","type":"date"}]'::jsonb),
 ('PROFORMA','Factura proforma','administrative','PRO','finance','documents.issue.finance',false,true,false,false,'[{"key":"items","label":"Serviços, quantidades e valores","type":"textarea","required":true},{"key":"valid_until","label":"Validade","type":"date"}]'::jsonb),
 ('EXTRACTO_CONTA_PACIENTE','Extracto de conta do paciente','report','ECP','finance','documents.issue.finance',false,true,false,false,'[{"key":"period","label":"Período","type":"text","required":true},{"key":"account_summary","label":"Movimentos e saldo","type":"textarea","required":true}]'::jsonb),
 ('MAPA_CAIXA','Mapa diário de caixa','report','MDC','finance','documents.issue.finance',false,false,false,false,'[{"key":"period","label":"Período","type":"date"},{"key":"cash_summary","label":"Resumo de caixa","type":"textarea","required":true}]'::jsonb),
 ('CONTRATO_TRABALHO','Contrato de trabalho','administrative','CTR','administration','documents.issue.admin',false,false,false,true,'[{"key":"employee","label":"Trabalhador","type":"text","required":true},{"key":"terms","label":"Condições contratuais","type":"textarea","required":true}]'::jsonb),
 ('FICHA_FUNCIONARIO','Ficha individual do funcionário','administrative','FIF','administration','documents.issue.admin',false,false,false,false,'[{"key":"employee","label":"Identificação do funcionário","type":"textarea","required":true},{"key":"employment","label":"Vínculo e função","type":"textarea"}]'::jsonb),
 ('MAPA_FERIAS','Mapa de férias','report','MF','administration','documents.issue.admin',false,false,false,false,'[{"key":"period","label":"Ano / período","type":"text","required":true},{"key":"employees","label":"Funcionários e datas","type":"textarea","required":true}]'::jsonb),
 ('ORDEM_SERVICO','Ordem de serviço','administrative','OS','administration','documents.issue.admin',false,false,false,false,'[{"key":"subject","label":"Assunto","type":"text","required":true},{"key":"instructions","label":"Instruções","type":"textarea","required":true}]'::jsonb),
 ('RELATORIO_GESTAO','Relatório de gestão','report','RG','administration','documents.issue.admin',false,false,false,false,'[{"key":"period","label":"Período","type":"text"},{"key":"summary","label":"Resumo de gestão","type":"textarea","required":true},{"key":"indicators","label":"Indicadores","type":"textarea"}]'::jsonb),
 ('REQUISICAO_MATERIAL','Requisição de material','administrative','RQM','administration','documents.issue.admin',false,false,false,false,'[{"key":"items","label":"Material e quantidades","type":"textarea","required":true},{"key":"purpose","label":"Finalidade","type":"textarea","required":true}]'::jsonb),
 ('NOTIFICACAO_INCIDENTE','Ficha de notificação de incidentes','clinical','FNI','quality','documents.issue.clinical',false,true,true,true,'[{"key":"incident_date","label":"Data / hora","type":"text"},{"key":"incident_description","label":"Descrição do incidente","type":"textarea","required":true},{"key":"actions","label":"Medidas tomadas","type":"textarea"}]'::jsonb),
 ('RECLAMACAO','Ficha de reclamação e sugestões','administrative','REC','quality','documents.issue.admin',false,false,false,false,'[{"key":"complainant","label":"Reclamante (opcional)","type":"text"},{"key":"description","label":"Descrição","type":"textarea","required":true},{"key":"resolution","label":"Tratamento / resposta","type":"textarea"}]'::jsonb),
 ('AUDITORIA_CLINICA','Relatório de auditoria clínica','report','RAC','quality','documents.issue.admin',false,false,true,true,'[{"key":"scope","label":"Âmbito","type":"textarea","required":true},{"key":"findings","label":"Constatações","type":"textarea","required":true},{"key":"actions","label":"Plano de acção","type":"textarea"}]'::jsonb),
 ('MANUTENCAO_EQUIPAMENTO','Relatório de manutenção de equipamentos','report','RMEQ','quality','documents.issue.admin',false,false,false,false,'[{"key":"equipment","label":"Equipamento","type":"text","required":true},{"key":"work","label":"Trabalho efectuado","type":"textarea","required":true},{"key":"next_maintenance","label":"Próxima manutenção","type":"date"}]'::jsonb)
 )
 insert into documents.document_templates(organization_id,document_code,display_name,category,numbering_prefix,next_number,enabled,paper_size,orientation,template_config,updated_by)
 select p_organization_id,c.document_code,c.display_name,c.category,c.prefix,1,
        (c.category<>'financial'), 'A4','portrait',
        jsonb_build_object('show_logo',true,'show_header',true,'show_patient',c.patient_required,'show_department',true,'show_professional',c.requires_professional,'show_signature',c.requires_signature,'show_footer',true,'module_key',c.module_key,'required_permission',c.permission_code,'reception_enabled',c.reception_enabled,'patient_required',c.patient_required,'requires_professional',c.requires_professional,'requires_signature',c.requires_signature,'fields',c.fields,'catalog_version',1),
        auth.uid()
 from catalog c
 on conflict(organization_id,document_code) do update set
 display_name=excluded.display_name,category=excluded.category,
 template_config=documents.document_templates.template_config || excluded.template_config,
 updated_at=now()
 where coalesce((documents.document_templates.template_config->>'catalog_version')::int,0)<1;
 get diagnostics v_count=row_count;
 return v_count;
end;
$$;

-- Seed the existing institution and automatically provision the same catalogue for new institutions.
select documents.seed_hospital_document_catalog(id) from core.organizations where status='active';

create or replace function documents.seed_catalog_after_organization_insert()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
 perform documents.seed_hospital_document_catalog(new.id);
 return new;
end;
$$;
drop trigger if exists trg_seed_hospital_document_catalog on core.organizations;
create trigger trg_seed_hospital_document_catalog
after insert on core.organizations
for each row execute function documents.seed_catalog_after_organization_insert();

-- Enforce the per-template permission before calling the existing immutable issuance engine.
create or replace function public.api_issue_document(
 p_organization_id uuid,p_document_code text,p_patient_id uuid,
 p_related_resource_type text,p_related_resource_id uuid,p_content jsonb
) returns jsonb
language plpgsql
set search_path=''
as $$
declare v_template documents.document_templates%rowtype; v_permission text;
begin
 if auth.uid() is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000'; end if;
 if p_organization_id is null or not core.is_org_member(p_organization_id) then
  raise exception 'ORGANIZATION_ACCESS_DENIED' using errcode='42501';
 end if;
 select * into v_template from documents.document_templates
 where organization_id=p_organization_id and document_code=upper(trim(p_document_code)) and enabled;
 if not found then raise exception 'DOCUMENT_TEMPLATE_NOT_FOUND_OR_DISABLED' using errcode='P0002'; end if;
 v_permission:=nullif(v_template.template_config->>'required_permission','');
 if v_permission is not null then
  if not (core.has_org_permission(p_organization_id,'documents.issue') or core.has_org_permission(p_organization_id,v_permission)) then
   raise exception 'DOCUMENT_ISSUE_PERMISSION_REQUIRED' using errcode='42501';
  end if;
 elsif not (core.has_org_permission(p_organization_id,'documents.issue') or
   (v_template.category<>'financial' and core.has_org_permission(p_organization_id,'reception.queue.manage'))) then
  raise exception 'DOCUMENT_ISSUE_PERMISSION_REQUIRED' using errcode='42501';
 end if;
 if coalesce((v_template.template_config->>'patient_required')::boolean,false) and p_patient_id is null then
  raise exception 'PATIENT_REQUIRED_FOR_DOCUMENT' using errcode='22023';
 end if;
 return documents.issue_document_internal(p_organization_id,p_document_code,p_patient_id,p_related_resource_type,p_related_resource_id,p_content);
end;
$$;
revoke all on function public.api_issue_document(uuid,text,uuid,text,uuid,jsonb) from public,anon;
grant execute on function public.api_issue_document(uuid,text,uuid,text,uuid,jsonb) to authenticated;
