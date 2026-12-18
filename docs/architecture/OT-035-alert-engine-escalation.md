# OT-035 — Motor transversal de alertas e escalonamento (rascunho)

## Estado e limites
Documento de arquitectura e critérios de aceitação. Não é SQL executável. Não foram criadas tabelas, triggers, funções, políticas, subscrições Realtime ou notificações. Não altera produção.

## Objectivo
Definir um motor transversal, auditável e multi-institucional para registar sinais operacionais, encaminhá-los aos destinatários autorizados, acompanhar o tratamento e escalar situações não resolvidas, sem duplicar os eventos clínicos/operacionais já existentes.

## Princípios
- O sistema de origem continua a ser a fonte de verdade do evento; o motor de alertas guarda uma referência e um resumo mínimo.
- Isolamento por organização, unidade e âmbito territorial. Acesso nacional apenas a agregados e metadados permitidos.
- Nenhuma notificação deve conter dados clínicos identificáveis, BI, contactos pessoais ou conteúdo sensível.
- Não converter alertas estatísticos em diagnóstico, decisão clínica, triagem automática ou ordem de tratamento.
- Alertas críticos de segurança do doente devem seguir os circuitos clínicos já aprovados pela instituição; o motor transversal não os substitui.
- Entrega, reconhecimento, comentário, escalonamento, resolução e reabertura devem ficar registados com autor, data, origem e motivo.
- Idempotência, deduplicação e limites de frequência para impedir tempestades de alertas.
- Falhas de entrega não podem apagar o alerta nem marcar falsamente como tratado.

## Tipos e fontes
Fontes candidatas, sujeitas a validação de esquema e autorização:
- Farmácia/logística: níveis abaixo do mínimo, ruptura iminente, validade próxima, transferência pendente ou divergência de inventário.
- Operações: camas/capacidade, indisponibilidade de equipamento, manutenção vencida, conectividade/sincronização.
- Administração: aprovações pendentes, prazos orçamentais e documentos em falha.
- Qualidade e monitorização: desvios de indicadores agregados e anomalias com dados suficientes.
- Helpdesk/IT: incidentes técnicos e prazos de resposta.
Cada tipo deve ter proprietário funcional, fonte, condição de disparo, severidade, janela de avaliação e acção humana esperada.

## Ciclo de vida
1. Detectado: evento candidato recebido ou regra avaliada.
2. Validado: verificações de fonte, âmbito, qualidade e deduplicação concluídas.
3. Aberto: alerta persistido com identificador estável.
4. Atribuído: encaminhado para função/equipa autorizada, não para utilizador arbitrário.
5. Reconhecido: responsável confirma recepção; não significa resolução.
6. Em tratamento: existe plano/nota de intervenção.
7. Escalado: prazo excedido ou condição de escalonamento satisfeita.
8. Resolvido: responsável regista resultado e evidência.
9. Reaberto: nova evidência ou recorrência justifica reabertura.
10. Arquivado: retenção e política institucional permitem fecho administrativo.
Transições inválidas devem ser rejeitadas no servidor e auditadas.

## Modelo lógico proposto (a validar; nomes não são migração)
- alert_rules: regra versionada, origem, condição, severidade, janela, estado, proprietário e datas de vigência.
- alert_instances: ocorrência, organização/unidade/território, regra e versão, referência de origem, resumo minimizado, severidade, estado, timestamps e chave de deduplicação.
- alert_assignments: destinatário funcional, âmbito, atribuição, prazo e histórico.
- alert_events: ledger append-only de transições e acções.
- alert_delivery_attempts: canal, tentativa, estado, código de erro e timestamp; sem conteúdo sensível.
- alert_escalation_policies: prazo, níveis, calendário e destinatários autorizados.
- alert_acknowledgements: reconhecimento, autor, data e comentário sanitizado.
- alert_metrics: agregados de desempenho, sem dados pessoais.
A decisão final sobre schemas, FKs, nomes, constraints e eventual reutilização de ledgers existentes depende do inventário completo e do desenho SQL revisto.

## Segurança e autorização
- RLS/FORCE RLS em todas as tabelas acessíveis por papéis de aplicação; schemas não expostos por omissão.
- Policies devem verificar organização e unidade, além do papel funcional. TO authenticated não é autorização suficiente.
- Sede Nacional: apenas agregados e metadados de rede; Direcção Provincial: apenas províncias atribuídas; unidade: apenas alertas da sua organização/unidade.
- Escrita através de RPCs estreitas, com validação de transições e permissões; preferir SECURITY INVOKER. Qualquer SECURITY DEFINER deve ter justificação, search_path fixo, auth.uid(), verificação explícita de âmbito e ACL mínima.
- Não publicar ledgers nem tabelas de alertas directamente em Realtime. Se necessário, emitir apenas sinal minimizado e autorizado ou usar RPC/polling controlado.
- Nunca colocar segredos, tokens, dados clínicos ou identificadores de pacientes em payloads, logs ou notificações.
- Registar acesso, alterações de regras, tentativas de entrega e acções administrativas.

## Operação, fiabilidade e retenção
- Outbox transaccional para desacoplar persistência e entrega; processamento idempotente.
- Backoff exponencial com limite, dead-letter/revisão manual e reprocessamento auditado.
- Deduplicação por origem + tipo + entidade não sensível + janela; cooldown configurável.
- Relógio e timezone normalizados; prazos com calendário institucional explícito.
- Retenção definida por categoria e obrigações legais; preservar trilho de auditoria conforme política aprovada.
- Métricas: tempo até reconhecimento, tempo até resolução, taxa de escalonamento, falhas de entrega, alertas repetidos e falsos positivos reportados.

## IA assistiva
A IA pode resumir tendências, explicar a regra activada e sugerir que área operacional reveja o caso. Deve apresentar fonte, período, qualidade dos dados, versão do modelo/regra e incerteza. Um responsável humano decide e regista a acção. A IA não encerra, reatribui, escala ou executa compras/transferências automaticamente.

## Plano de implementação
A. Inventariar eventos existentes, colunas, FKs, RLS, triggers, permissões e retenção.
B. Escolher 2-3 casos operacionais de baixo risco para piloto (por exemplo manutenção e helpdesk), sem começar por dados clínicos.
C. Definir catálogo de regras e matriz de funções/destinatários com responsáveis institucionais.
D. Preparar SQL aditivo, testes unitários, testes RLS multi-organização e plano de rollback.
E. Confirmar backup/ponto de recuperação recuperável e custos antes de DDL.
F. Implementar em ambiente não produtivo validado; testar idempotência, carga, falhas e reprocessamento.
G. Activar gradualmente por instituição, com feature flag e monitorização.
H. Só depois avaliar notificações externas e eventual Realtime minimizado.

## Critérios de aceitação
- Um evento de origem repetido não cria alertas duplicados dentro da janela definida.
- Utilizador de outra organização não consegue consultar, reconhecer, comentar ou resolver o alerta.
- Utilizador provincial não acede a outra província.
- Mudanças de estado inválidas são recusadas e auditadas.
- Falha do canal de entrega mantém o alerta aberto e reprocessável.
- Reconhecimento não equivale a resolução.
- Cada regra tem versão, proprietário, fonte e histórico.
- Payloads e logs não contêm dados clínicos identificáveis.
- Métricas e painéis respeitam agregação e âmbito de acesso.

## Bloqueios
Backup recuperável não confirmado; ambiente de desenvolvimento Supabase não confirmado; matriz institucional de destinatários ainda carece de validação. Nenhuma alteração de produção foi executada.
