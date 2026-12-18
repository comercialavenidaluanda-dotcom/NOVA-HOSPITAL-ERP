# OT-032 / OT-034 — Monitorização operacional e inteligência assistida

## Estado e âmbito
Documento técnico de desenho e preparação. Não é SQL executável. Não foram criadas tabelas, activadas publicações Realtime, alterados privilégios ou modificados módulos em produção.

## Evidência da auditoria read-only
- A publicação `supabase_realtime` não contém tabelas.
- Existem ledgers de eventos operacionais em `audit.audit_events`, `budget.workflow_events`, `clinical.diagnostic_analyzer_message_events`, `clinical.diagnostic_equipment_events`, `clinical.diagnostic_order_events`, `clinical.diagnostic_result_alert_events`, `fiscal.document_lifecycle_events`, `hospital.care_workflow_events`, `hospital.emergency_case_events`, `hospital.fixed_asset_events`, `hospital.inpatient_events`, `hospital.it_support_events`, `hospital.maintenance_events`, `hospital.maternity_events`, `hospital.nursing_care_events`, `hospital.procurement_events`, `hospital.surgical_case_events`, `insurance.workflow_events`, `patient.reception_visit_events` e `psychology.appointment_events`.
- Existem alertas laboratoriais em `clinical.diagnostic_result_alerts` e histórico em `clinical.diagnostic_result_alert_events`.
- Existem triggers de captura de eventos para pedidos e ordens de manutenção; vários ledgers têm protecção contra UPDATE/DELETE.
- Não foi demonstrado um motor transversal nacional de alertas nem um canal Realtime nacional.

## Arquitectura proposta

### 1. Camada de eventos
Reutilizar os ledgers existentes como fonte de verdade. Não copiar payloads clínicos integrais para uma fila nacional. Criar, após aprovação e revisão de backup, uma camada aditiva de eventos operacionais minimizados:
- identificador técnico do evento;
- organização e unidade;
- categoria operacional;
- tipo de evento e severidade;
- instante de ocorrência e ingestão;
- estado de processamento;
- referência ao registo de origem, sem dados clínicos no payload;
- chave de idempotência e versão do esquema.

A camada deve ser append-only, com retenção definida, deduplicação, retries limitados, dead-letter controlado e métricas de atraso. Os consumidores devem ser idempotentes.

### 2. Tempo real
Não publicar tabelas clínicas, de pacientes, resultados laboratoriais, eventos de internamento ou ledgers completos em Realtime.
O Realtime, se aprovado, deve transmitir apenas notificações mínimas de actualização, sem nomes, BI, diagnósticos, identificadores de pacientes ou conteúdo de documentos. A autorização é verificada no servidor; subscrições são limitadas à organização/unidade e ao âmbito territorial autorizado. O cliente volta a consultar RPCs agregadas protegidas por RLS.
Para a Sede Nacional, usar apenas um feed de estado agregado e não um canal de eventos clínicos.

### 3. Indicadores e painéis
Criar read models/RPCs agregadas para:
- estado e disponibilidade das unidades;
- ocupação de camas e capacidade instalada;
- volume de urgências e tempos operacionais, quando os dados existirem;
- disponibilidade de medicamentos e alertas de ruptura;
- manutenção e equipamentos indisponíveis;
- conectividade, sincronização e atraso de dados, apenas com telemetria real;
- RH em totais agregados, sem dados pessoais;
- orçamento e execução, sujeitos às permissões financeiras.

Cada indicador deve guardar unidade de medida, período, denominador, origem, instante da última actualização e qualidade. Dados em falta devem surgir como “Sem dados validados”.

### 4. Motor de alertas OT-035
Catálogo de regras versionadas com:
- condição e limiar aprovados por domínio;
- severidade informativa/baixa/média/alta/crítica;
- janela de avaliação e cooldown;
- destinatários por função e âmbito;
- estado aberto, reconhecido, em tratamento, resolvido ou fechado;
- escalonamento, prazo e histórico imutável;
- supressão de duplicados e trilho de auditoria.

Alertas clínicos existentes permanecem sob responsabilidade clínica da instituição. A camada nacional recebe, quando legalmente permitido, apenas contagens e estados agregados. Não emitir recomendações clínicas automáticas.

### 5. IA assistiva OT-034
A IA poderá detectar desvios estatísticos, tendências e anomalias de abastecimento/capacidade, gerar explicações e sugerir prioridades operacionais. Cada sugestão deve incluir:
- indicadores e período usados;
- fonte, qualidade e limitações;
- regra/modelo e versão;
- confiança calibrada ou indicação de incerteza;
- explicação legível e opção de revisão humana;
- decisão humana, responsável e resultado, quando registados.

A IA não diagnostica, prescreve, altera triagem, prioriza pacientes, encerra alertas nem executa compras ou transferências autonomamente.

## Segurança e privacidade
- Manter isolamento por organização e unidade; acesso nacional/provincial depende de concessão explícita e auditada.
- Painéis nacionais só recebem agregados com limiar anti-reidentificação.
- Proibir payload clínico, identificadores directos e conteúdo documental nos canais Realtime nacionais.
- Aplicar RLS/FORCE RLS, grants mínimos, RPCs com verificação de âmbito e testes negativos entre organizações.
- Separar telemetria técnica de dados clínicos e limitar retenção.
- Registar leitura administrativa, alterações de regras, reconhecimento e escalonamento.

## Plano de implementação
A. Mapear esquema, chaves, políticas RLS e triggers dos ledgers existentes; identificar eventos duplicados e origem de cada métrica.
B. Definir catálogo de eventos minimizados e regras de agregação; rever ameaças, privacidade e retenção.
C. Preparar SQL aditivo para revisão, sem aplicar: fila/outbox, índices, funções RPC, políticas, grants, testes e rollback.
D. Implementar consumidores e painéis em branch GitHub, com dados sintéticos claramente identificados.
E. Testar idempotência, falhas, reprocessamento, latência, isolamento entre duas organizações e ausência de dados clínicos no payload.
F. Só depois de backup recuperável confirmado e aprovação do SQL, aplicar migração em ambiente autorizado.
G. Activar Realtime de forma gradual apenas para notificações mínimas; medir consumo e custos.
H. Homologar regras de alertas, explicabilidade da IA, revisão humana, auditoria e continuidade operacional.

## Critérios de aceitação
- Nenhuma fuga de dados entre organizações, unidades ou províncias.
- Nenhum dado clínico identificável nos canais nacionais.
- Eventos duplicados não duplicam alertas nem indicadores.
- Reprocessamento não perde nem altera o histórico.
- Cada indicador mostra fonte e instante de actualização.
- Dados ausentes não são inventados.
- Alertas têm responsável, prazo, histórico e escalonamento.
- Sugestões da IA são explicáveis e requerem validação humana.
- Modo degradado mantém operação institucional quando Realtime/IA estão indisponíveis.

## Bloqueios
- Backup/ponto de recuperação recuperável não confirmado.
- Testes de isolamento negativos ainda não executados.
- Não existe publicação Realtime configurada.
- O catálogo territorial oficial completo ainda requer validação.
- Não foi confirmado ambiente Supabase de desenvolvimento sem custo adicional.

## Estado
Auditoria e desenho apenas. Sem DDL, DML, GRANT, alterações RLS, activação Realtime, alterações frontend, merge ou deploy.
