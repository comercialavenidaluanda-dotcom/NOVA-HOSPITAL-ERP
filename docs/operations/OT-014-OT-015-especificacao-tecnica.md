# Especificação técnica — OT-014 e OT-015
**Projecto:** NOVA HOSPITAL ERP  
**Estado:** Especificação para revisão; não constitui implementação  
**Base de auditoria:** branch `main`, árvore do repositório consultada em 16-12-2026  
**Princípio:** evolução incremental, multi-instituição, sem duplicação de estruturas nem alterações destrutivas.

## 1. Objectivo e limites

Este documento define o âmbito funcional e técnico inicial de:

- **OT-014 — Manutenção e infra-estruturas:** instalações, activos técnicos, manutenção preventiva/correctiva e ordens de serviço.
- **OT-015 — Informática e Helpdesk:** assistência aos utilizadores, equipamentos informáticos, aplicações, redes, acessos e incidentes tecnológicos.

A aprovação desta especificação não autoriza, por si só, migrações de base de dados, alterações de permissões, publicação em produção, eliminação de dados ou contratação de serviços pagos. Essas operações exigem revisão técnica e validação própria.

## 2. Evidência existente e regras de reutilização

A auditoria inicial ao repositório identificou:

- `core.organizations`, `core.facilities` e `core.departments` como referências institucionais e organizacionais já utilizadas.
- Estruturas centrais de utilizadores, perfis e permissões no domínio `core`.
- `clinical.diagnostic_equipment` e `clinical.diagnostic_equipment_events`, já usadas para equipamentos de diagnóstico e respectivo histórico.
- A migração `20261203113000_ot003_lis_inventory_equipment_quality_foundation_v1.sql` cria as estruturas de equipamento de diagnóstico e políticas RLS próprias.

**Regra de não duplicação:** os equipamentos de laboratório/imagiologia já registados em `clinical.diagnostic_equipment` não devem ser copiados para um segundo inventário. A OT-014 deverá consultar/integrar esses registos e, se necessário, introduzir uma relação de activo comum após auditoria de chaves, permissões e integridade referencial. Activos de edifícios, climatização, geradores, mobiliário técnico e outros equipamentos não clínicos poderão ter registo próprio, desde que não exista já entidade equivalente.

**Verificação obrigatória antes de qualquer migração:** inventariar todos os esquemas, tabelas, funções, triggers, enumerações, políticas RLS, grants e catálogos de permissões da base de dados efectiva. A árvore GitHub e as migrações versionadas não substituem a confirmação do estado real do Supabase.

## 3. OT-014 — Manutenção e infra-estruturas

### 3.1 Perfis e responsabilidades

- **Responsável de manutenção:** configura planos, valida prioridades e acompanha indicadores.
- **Técnico interno:** recebe e executa ordens de serviço dentro da sua competência.
- **Responsável da unidade/departamento:** comunica avarias, acompanha o pedido e confirma a reposição do serviço.
- **Aprovisionamento/compras:** recebe necessidades de peças e materiais; a compra mantém-se no fluxo próprio de compras.
- **Auditor/gestor institucional:** consulta histórico e indicadores conforme as permissões atribuídas.

Atribuições profissionais, habilitações e validações de segurança devem ser configuráveis pela instituição. O sistema não deve presumir que qualquer técnico pode intervir em equipamento clínico, eléctrico ou de segurança.

### 3.2 Funcionalidades

1. Registo e consulta de activos técnicos não cobertos por inventários existentes.
2. Localização por instituição, unidade, edifício, piso, sala e departamento, conforme a estrutura disponível.
3. Classificação: instalações, electricidade, canalização, climatização, geradores/UPS, segurança, mobiliário técnico, informática e outros.
4. Plano de manutenção preventiva com periodicidade, próxima data e responsável.
5. Abertura de pedido de intervenção por avaria, inspecção ou manutenção programada.
6. Conversão do pedido em ordem de serviço, com prioridade, técnico, prazo e estado.
7. Registo de diagnóstico, tarefas, horas, materiais, fornecedor, custos e evidências/documentos.
8. Estados controlados: submetida, triagem, aprovada, atribuída, em execução, suspensa/aguarda peça, concluída, validada e cancelada.
9. Confirmação de reposição em serviço pelo responsável autorizado.
10. Histórico imutável de transições e intervenções, com autor e data.
11. Alertas de manutenção vencida, prazos ultrapassados e activos indisponíveis.
12. Relatórios de disponibilidade, reincidência, tempo de resolução e custo por unidade/categoria.

### 3.3 Modelo lógico candidato (não são nomes finais de tabelas)

| Entidade lógica | Finalidade e relações |
|---|---|
| Activo técnico | Identificação, código, categoria, fabricante/modelo/série, localização, criticidade e estado; ligado à organização e unidade. |
| Localização técnica | Edifício/piso/sala ou referência equivalente, subordinada à unidade. Reutilizar estrutura existente se disponível. |
| Plano preventivo | Activo, periodicidade, tarefas, responsável, próxima execução e estado. |
| Pedido de manutenção | Origem, descrição, categoria, prioridade, solicitante, localização e activo opcional. |
| Ordem de serviço | Pedido associado, técnico/equipa, prazo, estado, diagnóstico e conclusão. |
| Intervenção | Registo cronológico de trabalho, horas, resultado, peças e documentos. |
| Movimento de material | Referência ao módulo de stocks/aprovisionamento; não manter stock paralelo. |
| Histórico de estado | Transições append-only com actor, instante e motivo. |

Os activos clínicos de diagnóstico deverão manter a sua identidade e histórico em `clinical.diagnostic_equipment` e `clinical.diagnostic_equipment_events`. A solução de integração pode ser uma referência cruzada ou uma vista/RPC autorizada; só se justifica uma migração de dados se a auditoria demonstrar necessidade e existir plano de reconciliação sem perda de histórico.

### 3.4 Permissões candidatas

Os identificadores abaixo são propostas semânticas, não permissões confirmadas no catálogo actual:

- `maintenance.read`
- `maintenance.request.create`
- `maintenance.request.manage`
- `maintenance.work_order.assign`
- `maintenance.work_order.execute`
- `maintenance.work_order.validate`
- `maintenance.asset.manage`
- `maintenance.plan.manage`
- `maintenance.report.read`

Antes de as adoptar, comparar com o catálogo real e reutilizar permissões equivalentes. Aplicar o padrão de autorização existente, sempre limitado a organização e, quando aplicável, unidade/departamento. Não conceder acesso global por conveniência.

## 4. OT-015 — Informática e Helpdesk

### 4.1 Perfis e responsabilidades

- **Utilizador/colaborador:** abre e acompanha os seus pedidos e acrescenta informação.
- **Agente de Helpdesk:** classifica, responde, atribui prioridade e resolve pedidos.
- **Técnico especializado:** executa tarefas de hardware, software, rede ou ERP.
- **Coordenador de TI:** gere filas, escalonamentos, níveis de serviço, activos e relatórios.
- **Administrador institucional:** configura categorias, equipas e permissões da sua instituição.
- **Auditor:** consulta trilho de auditoria e indicadores autorizados.

### 4.2 Funcionalidades

1. Portal de pedidos acessível a partir do ERP, com criação e consulta pelo próprio utilizador.
2. Categorias: hardware, software, ERP, rede/Internet/Wi-Fi, impressão, contas/acessos, segurança e outros.
3. Classificação por impacto e urgência, com prioridade calculada ou confirmada pelo agente.
4. Atribuição a fila, equipa e técnico responsável.
5. Estados: novo, triagem, atribuído, em tratamento, aguarda utilizador, aguarda fornecedor, resolvido, fechado e reaberto.
6. Comentários e comunicação com o requerente, mantendo histórico.
7. SLA configurável por instituição, categoria e prioridade, com calendário de serviço.
8. Escalonamento por incumprimento ou criticidade.
9. Inventário lógico de equipamentos informáticos, sem duplicar activos existentes.
10. Registo de intervenções, substituições, empréstimos e devoluções, se aprovados no âmbito de gestão patrimonial.
11. Base de conhecimento com artigos aprovados e controlo de versões.
12. Relatórios de volume, tempo de primeira resposta, tempo de resolução, reaberturas e cumprimento de SLA.
13. Incidentes de segurança com acesso restrito, encaminhamento para responsável autorizado e registo de evidências sem expor segredos.

### 4.3 Modelo lógico candidato (não são nomes finais de tabelas)

| Entidade lógica | Finalidade e relações |
|---|---|
| Pedido/ticket | Organização, unidade, requerente, categoria, assunto, descrição, impacto, urgência, prioridade e estado. |
| Fila/equipa de suporte | Unidade de encaminhamento e técnicos elegíveis. |
| Atribuição | Ticket, técnico/equipa, actor, data e motivo. |
| Interacção | Comentários, respostas e anexos com visibilidade interna/externa. |
| SLA | Regras de resposta/resolução, calendário, pausas e escalonamento. |
| Categoria e serviço | Catálogo configurável de tipos de pedido e serviço afectado. |
| Activo informático | Relação com inventário patrimonial ou registo de activos existente; não criar duplicados. |
| Artigo de conhecimento | Conteúdo aprovado, versão, categoria, autor e estado de publicação. |
| Histórico de estado | Eventos append-only, actor, instante e motivo. |

### 4.4 Permissões candidatas

Identificadores propostos, sujeitos a reconciliação com o catálogo real:

- `it.support.read`
- `it.support.request.create`
- `it.support.request.read_own`
- `it.support.ticket.manage`
- `it.support.ticket.assign`
- `it.support.ticket.resolve`
- `it.support.ticket.close`
- `it.support.asset.manage`
- `it.support.sla.manage`
- `it.support.knowledge.manage`
- `it.support.security_incident.read`

O acesso a incidentes de segurança, credenciais, logs técnicos e anexos deverá ser especialmente restrito. Nunca guardar palavras-passe, tokens, chaves privadas ou códigos de recuperação em tickets.

## 5. Requisitos transversais de segurança e dados

1. Todas as entidades operacionais devem estar ligadas a uma organização; unidade/departamento quando aplicável.
2. RLS activa e testada para cada tabela exposta a utilizadores autenticados.
3. Sem privilégios de leitura/escrita para `anon` nas tabelas operacionais.
4. Preferir RPCs transaccionais para mudanças de estado, atribuições, encerramentos e operações compostas.
5. Validar autorização no servidor; ocultar botões no frontend não é controlo de segurança.
6. Histórico de auditoria append-only para operações relevantes.
7. Anexos em Storage privado, com políticas de leitura/escrita por organização e ticket/ordem.
8. Não colocar dados clínicos de pacientes nos tickets de TI ou manutenção; usar identificadores de incidente não clínicos quando necessário.
9. Não registar segredos, palavras-passe ou tokens nos logs.
10. Isolamento negativo obrigatório: utilizador da instituição A não consulta, altera ou descarrega dados da instituição B.
11. Exportações e relatórios respeitam o mesmo escopo de permissões.
12. Retenção, arquivo e eliminação devem obedecer à política institucional e às obrigações legais; sem eliminação automática nesta fase.

## 6. Integrações e limites entre módulos

- **Core institucional:** organizações, unidades, departamentos, membros e permissões existentes.
- **Farmácia/aprovisionamento/compras:** pedidos de peças e materiais encaminhados para os fluxos existentes; sem inventário paralelo.
- **Gestão patrimonial (OT-017):** coordenar identificadores e propriedade do inventário de activos; evitar construir dois registos mestres.
- **Diagnóstico (OT-003):** integrar equipamentos e eventos existentes, sem copiar dados.
- **Notificações:** reutilizar mecanismo existente, após auditoria; não introduzir fornecedor pago sem aprovação.
- **Documentos:** reutilizar o motor documental comum existente, se aplicável, para ordens de serviço e relatórios.
- **Autenticação:** reutilizar sessão e identidade institucional; Helpdesk não cria contas paralelas.

## 7. Interfaces propostas

### OT-014
- Painel de manutenção: ordens abertas, activos indisponíveis, manutenção vencida e prioridades.
- Activos: pesquisa, filtros por unidade/categoria/estado e ficha de activo.
- Calendário: intervenções preventivas e inspecções.
- Ordens de serviço: fila, detalhe, atribuição, execução, materiais, validação e histórico.
- Relatórios: disponibilidade, custos e tempos de resolução.

### OT-015
- Portal do colaborador: novo pedido, meus pedidos e respostas.
- Consola Helpdesk: fila, filtros, prioridades, SLA, atribuição e escalonamento.
- Ficha do ticket: descrição, histórico, anexos, notas internas e comunicação.
- Inventário TI: equipamento, utilizador responsável, localização e estado, integrado com OT-017.
- Base de conhecimento: pesquisa e artigos aprovados.
- Painel de TI: volume, SLA, backlog e tendências.

As interfaces devem respeitar os padrões visuais e de navegação já existentes no `index.html`; não criar uma aplicação paralela.

## 8. Plano de implementação controlada

### Fase 0 — Auditoria complementar (obrigatória)
- Inventariar schemas/tabelas reais no Supabase.
- Procurar entidades existentes de manutenção, chamados, activos, locais, equipas, notificações, anexos e auditoria.
- Inspeccionar catálogo de permissões, funções, triggers, políticas RLS e grants.
- Mapear todas as referências a `clinical.diagnostic_equipment`.
- Verificar módulos, navegação, controlo de acesso e APIs existentes no frontend.
- Comparar migrações GitHub com o estado real da base de dados; não reaplicar migrações.

### Fase 1 — desenho final
- Diagrama entidade-relação e dicionário de dados.
- Matriz de perfis/permissões.
- Fluxos e transições de estado.
- Estratégia de integração de activos e stocks.
- Plano de migração/reconciliação, se necessário.
- Casos de teste e plano de reversão.

### Fase 2 — implementação OT-014
- Migrações incrementais e reversíveis apenas após revisão.
- APIs/RPCs transaccionais e RLS.
- Interface de manutenção integrada no ERP.
- Testes unitários, de autorização e multi-instituição.

### Fase 3 — implementação OT-015
- Tickets, filas, atribuições, SLA e histórico.
- Portal do utilizador e consola de suporte.
- Integração de inventário e notificações existentes.
- Testes de autorização e isolamento multi-instituição.

### Fase 4 — homologação
- Testes com dados sintéticos identificados.
- Testes de utilizador com perfis de solicitante, técnico, coordenador e auditor.
- Testes de anexos, exportações, auditoria e falhas de rede.
- Verificação de regressão dos módulos existentes.
- Validação em ambiente de teste/Vercel antes de qualquer promoção.

## 9. Critérios de aceitação

### OT-014
- Um utilizador autorizado abre pedido para a sua unidade.
- O responsável converte/atribui o pedido a ordem de serviço.
- O técnico regista diagnóstico, tarefas, materiais e conclusão.
- A validação encerra a ordem sem apagar o histórico.
- O plano preventivo gera intervenções e alertas dentro do calendário configurado.
- Equipamentos de diagnóstico existentes continuam acessíveis sem duplicação.
- Utilizadores de outra instituição não conseguem consultar ou alterar o registo.
- O painel apresenta contagens calculadas a partir de dados autorizados, sem valores fictícios.

### OT-015
- Um colaborador abre e acompanha apenas os pedidos a que tem acesso.
- O Helpdesk classifica, atribui, responde e escala um ticket.
- O SLA calcula tempos de acordo com calendário e pausas.
- O ticket mantém histórico completo de interacções e mudanças de estado.
- Incidentes de segurança ficam limitados a perfis autorizados.
- Anexos não podem ser acedidos por utilizadores de outra instituição.
- O inventário não duplica activos já geridos por OT-014/OT-017.
- Os relatórios respeitam organização, unidade e permissões.

### Critérios transversais de publicação
- Sem falhas críticas de RLS, grants ou isolamento.
- Sem regressões nos módulos existentes.
- Testes automatizados e evidências registadas.
- Revisão do código e aprovação por pull request.
- Publicação apenas após aceitação explícita e plano de reversão.

## 10. Riscos e decisões pendentes

- **Catálogo de permissões:** os nomes propostos ainda não foram confirmados no Supabase.
- **Inventário patrimonial:** OT-017 deverá definir a fonte de verdade para activos transversais; OT-014/015 não devem criar inventários concorrentes.
- **Estrutura física:** confirmar se já existem edifícios, pisos e salas ou se a localização deve começar com campos controlados.
- **SLA:** definir calendários, horários, feriados e prioridades por instituição.
- **Notificações:** confirmar mecanismo disponível e custos antes de activar canais externos.
- **Equipamento clínico:** definir validação técnica e responsabilidade profissional para intervenções.
- **Base de dados:** validar o estado efectivo do Supabase antes de propor SQL final.

## 11. Estado deste documento

- Auditoria inicial do repositório: realizada.
- Especificação funcional/técnica preliminar: documentada.
- Auditoria completa do Supabase: pendente.
- Modelo físico final e permissões confirmadas: pendentes.
- Migrações, APIs e interfaces: não implementadas por este documento.
- Deploy e homologação: não realizados.

**Regra de execução:** preservar a arquitectura e os dados existentes; qualquer alteração técnica deve ser incremental, revista, testada e apresentada em pull request antes de integração na branch principal.
