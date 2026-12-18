# OT-037 — Auditoria de integração e preparação técnica (18/12/2026)

## Estado
Auditoria read-only e documento de preparação. Nenhum SQL de escrita, migração, alteração de RLS/grants, publicação Realtime, edição de frontend ou deploy foi executado nesta OT. As funções de integração que escrevem dados foram apenas lidas; não foram invocadas.

## Âmbito verificado
- Projecto Supabase oficial `kpeoczaqxucumgunfweq`, ligação Supabase previamente confirmada.
- Repositório `comercialavenidaluanda-dotcom/NOVA-HOSPITAL-ERP`, branch Draft `draft/ot031-ot033-territorial-architecture`.
- Ficheiros `index.html` e `analytics-statistics-module.js`.
- Definições e privilégios da função `public.api_accounting_sync_operational_sources` e da função interna `accounting.sync_operational_sources_internal`.
- Colunas dos ledgers operacionais seleccionados e estado actual dos avisos Supabase.

## 1. Integração frontend / Supabase

### index.html
- SHA observado: `dc708573db4429e091fe39d6ba66ee1821a1025f`.
- Conteúdo consultado: 696.245 caracteres, 3.662 linhas.
- O ficheiro expõe `window.NOVA_ERP_API` (linha 3649), incluindo acesso ao cliente Supabase, utilizador, organização, helpers de UI e emissão de documentos.
- O módulo de estatísticas está incluído por `<script src="./analytics-statistics-module.js"></script>` (linha 3658).
- Os módulos de cirurgia, maternidade, pediatria, segurança, reabilitação/cuidados domiciliários, manutenção/helpdesk, estatísticas, activos fixos e procurement aparecem incluídos no fim do ficheiro.
- Não foram encontrados os literais `supabase.channel` nem `Realtime` no conteúdo integral consultado. Isto confirma apenas que estes marcadores não aparecem em `index.html`; não prova ausência de canais noutros ficheiros ou serviços.

### analytics-statistics-module.js
- SHA observado: `c8fe7f36c313822b6037c93dd2c03fca78f5c3d3`.
- Usa a ponte `window.NOVA_ERP_API`, carrega unidades/departamentos da organização activa e chama a RPC `get_organization_reporting_analytics` com organização, período, unidade e departamento.
- A interface prevê exportação CSV condicionada por `can_export`.
- O módulo não contém `supabase.channel`, `.subscribe()` ou `setInterval`; a actualização observada é accionada pelo utilizador/período, não por subscrição Realtime.
- O módulo apresenta dados agregados institucionais. Não deve ser reutilizado como painel nacional sem uma RPC nacional separada e autorização territorial explícita.

### Conclusão de integração
Existe uma ponte frontend/Supabase e o módulo de estatísticas está ligado por script. A auditoria confirma um fluxo de consulta RPC institucional, mas não confirma a integração funcional de todos os módulos nem a existência de monitorização em tempo real no frontend. É necessária uma matriz de scripts, módulos, RPCs, erros de consola e fluxos de utilizador para fechar essa avaliação.

## 2. Função interna de integração contabilística

### Cadeia observada
- `public.api_accounting_sync_operational_sources(p_organization_id,p_start_date,p_end_date)` é `SECURITY DEFINER`, com `search_path` vazio, exige utilizador autenticado e `core.password_rotation_access_allowed()`, e delega na função interna.
- `accounting.sync_operational_sources_internal(p_org,p_start_date,p_end_date)` também é `SECURITY DEFINER`, com `search_path` vazio.
- Ambas as funções consultadas: EXECUTE por `authenticated`; sem EXECUTE por `anon`.

### Controlos encontrados
- A função interna exige `auth.uid()`, pertença à organização via `core.is_org_member(p_org)` e permissão `accounting.post`.
- Exige também `finance.read`.
- Limita o intervalo a datas válidas e máximo de 366 dias.
- Filtra facturas, pagamentos e dispensas por `organization_id=p_org`.
- Verifica contas/journals e períodos contabilísticos abertos.
- Cria lançamentos com estado `draft`; o retorno declara `posted_automatically=false`.
- Usa unicidade de origem para evitar duplicação de lançamentos, e reporta duplicados, períodos fechados, mapeamentos em falta, pagamentos sem factura contabilizada e métodos não suportados.

### Riscos / verificações ainda necessárias
- A execução é uma operação de escrita: deve ser testada apenas com dados sintéticos e autorização explícita, nunca como parte desta auditoria read-only.
- Validar que as contas e journals configurados são os correctos para cada organização e que os mapeamentos respeitam a política contabilística aplicável.
- Rever o tratamento de pagamentos parciais, estornos, pagamentos por Multicaixa/mobile money/seguradoras e eventuais diferenças entre total da factura, IVA e descontos.
- Confirmar que a chave de idempotência e a restrição única correspondem à semântica pretendida para todas as origens.
- Confirmar que os lançamentos em rascunho são revistos e aprovados por pessoa autorizada antes de qualquer contabilização.
- Rever as funções internas chamadas por outros fluxos e testar negações de acesso entre organizações.
- Não alterar EXECUTE em bloco: o aviso do Advisor não demonstra, por si só, que a função é explorável; a autorização interna é relevante, mas carece de testes negativos.

## 3. Ledgers de eventos existentes

Foram confirmadas as seguintes estruturas e colunas principais:
- `audit.audit_events`: organização, unidade, actor, tipo/acção, recurso, finalidade, motivo, metadata, timestamp e request_id.
- `hospital.maintenance_events`: organização, unidade, pedido/ordem de trabalho, tipo e transição de estado, nota, actor e metadata.
- `hospital.it_support_events`: organização, unidade, ticket, tipo e transição de estado, nota, actor e metadata.
- `hospital.inpatient_events`: organização, unidade, departamento, admissão, tipo, estados, event_data, actor e timestamp.
- `hospital.emergency_case_events`: organização, caso de urgência, estados, nota, metadata, actor e timestamp.
- `clinical.diagnostic_order_events`: organização, pedido de diagnóstico, estados, nota, actor e timestamp.
- `clinical.diagnostic_equipment_events`: organização, unidade, equipamento, tipo, data, resultado, notas, actor e timestamp.
- `patient.reception_visit_events`: organização, visita, tipo, estados, actor, metadata e timestamp.
- `pharmacy.stock_movements`: organização, unidade, local, lote, medicamento, tipo, quantidade, referência, motivo, responsável e timestamp.

### Implicações para OT-035
- Existem fontes adequadas para um piloto de alertas em manutenção e helpdesk sem criar novos eventos de origem.
- Os ledgers clínicos e de recepção podem conter referências a episódios e metadata; não devem ser publicados directamente em Realtime nem enviados em payloads de notificação.
- Alguns ledgers não têm `facility_id` explícito. O âmbito da unidade deve ser resolvido através de FK validada para o recurso de origem, e nunca inferido de texto livre.
- Antes de construir o motor, verificar RLS/FORCE RLS, FKs, grants, políticas de escrita append-only, índices e triggers de cada ledger.
- A camada de alertas deve guardar referência mínima e contexto operacional sanitizado, não copiar metadata clínica.

## 4. Avisos actuais do Supabase

A leitura de issues devolveu, entre outros:
- Protecção contra palavras-passe comprometidas desactivada (`auth_leaked_password_protection`).
- Cinco avisos de performance RLS nas políticas de `hospital.procurement_requisition_items` e `hospital.procurement_requisitions`, por reavaliação de funções auth por linha.
- Doze avisos de funções `SECURITY DEFINER` executáveis por `authenticated` no schema `public`.

Os avisos devem ser tratados individualmente, com revisão de dependências e regressão. Não foi feita qualquer alteração. A protecção de palavras-passe deve ser avaliada e activada pelo administrador após validação de impacto e configuração.

## 5. Plano de execução proposto

1. Concluir a matriz de scripts/módulos/RPCs do frontend e identificar erros reais por módulo.
2. Inspeccionar integralmente RLS, FORCE RLS, grants, FKs, triggers e índices dos ledgers candidatos a alertas.
3. Preparar testes sintéticos multi-organização para a cadeia contabilística e para leitura/escrita dos eventos.
4. Definir o piloto OT-035 limitado a manutenção e helpdesk, com payload mínimo e sem dados clínicos.
5. Desenhar RPCs e outbox aditivos; submeter SQL completo, testes e rollback para revisão.
6. Confirmar backup recuperável e ambiente de teste autorizado antes de qualquer alteração.
7. Implementar apenas depois de aprovação explícita e validar Advisors, testes de regressão e isolamento.

## Decisão OT-037
**Auditoria parcial concluída; implementação não autorizada nem iniciada.** Foram confirmados pontos de integração reais, a cadeia de contabilização em rascunho e os ledgers existentes. A OT-037 permanece aberta até concluir a matriz de módulos e os testes negativos. Não se declara homologação de produção.
