# OT-036 — Segurança, auditoria e homologação de produção (rascunho)

## Estado
Plano de homologação e controlo. Não constitui aprovação de produção. Não foram executados testes de intrusão, migrações, alterações de permissões, deploy ou activação de funcionalidades nesta etapa.

## Objectivo
Estabelecer evidência verificável de segurança, integridade, continuidade e prontidão operacional para o NOVA HOSPITAL ERP, incluindo a futura camada territorial, monitorização e alertas, sem interromper módulos existentes.

## Portas obrigatórias antes de produção
1. Inventário e baseline: commit/branch, migrações aplicadas, schemas, tabelas, funções, views, triggers, extensões, grants, RLS/FORCE RLS e integrações.
2. Recuperação: backup/snapshot com data, projecto, método, retenção e prova de restauração. Um backup não testado não é evidência suficiente.
3. Revisão: SQL integral, dependências, impacto, plano de execução, rollback e critérios de abortar.
4. Segurança: testes positivos e negativos de autenticação, autorização, isolamento e exposição de dados.
5. Funcionalidade: fluxos críticos completos, regressão dos módulos existentes e reconciliação de dados.
6. Operação: observabilidade, gestão de incidentes, suporte, monitorização, capacidade, recuperação e responsáveis.
7. Aprovação: relatório de evidências, riscos residuais, responsáveis e autorização formal para cada fase.

Se uma porta falhar, a alteração não avança para produção. Deve ser registado o motivo e a acção correctiva.

## Matriz mínima de segurança
### Identidade e sessão
- Verificar convite, activação, recuperação, expiração/rotação de palavra-passe, revogação de sessão e MFA quando disponível.
- Não usar user_metadata editável pelo utilizador para autorização.
- Confirmar que os tokens e sessões são tratados de acordo com o risco e que utilizadores desligados perdem acesso conforme política.

### Autorização e multi-tenancy
- Testar pelo menos duas organizações, duas unidades e perfis distintos.
- Testar SELECT, INSERT, UPDATE, DELETE e RPC em contexto permitido e proibido.
- Testar tentativa de trocar organization_id, facility_id, patient_id ou identificadores relacionados.
- Confirmar que UPDATE tem política SELECT adequada e USING + WITH CHECK.
- Confirmar que o acesso territorial nacional/provincial não concede acesso a processos clínicos.
- Verificar views com security_invoker quando aplicável e funções SECURITY DEFINER uma a uma: proprietário, search_path, auth.uid(), validação de âmbito, grants, chamadas internas e dados devolvidos.
- Não revogar grants em massa; cada alteração deve ter análise de dependências e regressão.

### Dados e privacidade
- Classificar dados pessoais, clínicos, financeiros e operacionais.
- Minimizar campos em RPCs, relatórios, logs, notificações e exportações.
- Testar exportação, impressão, PDFs, anexos, URLs e controlo de acesso a documentos.
- Definir retenção, arquivo, eliminação e trilho de auditoria de acordo com requisitos legais e política institucional.
- Usar dados sintéticos nos testes; proibir cópia de dados clínicos reais para ambientes não produtivos sem base e salvaguardas aprovadas.

### Aplicação e integrações
- Verificar segredos apenas no servidor; nunca expor service_role, chaves secretas ou credenciais no frontend.
- Validar CORS, redirect URLs, headers, validação de entradas, rate limits e tratamento de erros.
- Verificar dependências, lockfiles, vulnerabilidades e artefactos de build.
- Testar falhas de rede, indisponibilidade de serviços externos, duplicação de pedidos e reprocessamento.
- Confirmar que operações financeiras, farmácia, documentos e fluxos clínicos têm autorização e idempotência adequadas.

## Testes de homologação funcional
- Autenticação e associação institucional.
- Cadastro, pesquisa, validação de duplicados e identificação do paciente.
- Consulta, urgência, internamento, enfermagem, maternidade, bloco, psicologia e diagnósticos.
- Farmácia, inventário, transferências e reconciliação de stock.
- Facturação, pagamentos, seguros, contabilidade e documentos fiscais, com validação AGT quando aplicável.
- Recursos humanos, manutenção, helpdesk, compras e orçamento.
- Relatórios, auditoria, exportações e documentos PDF.
- Administração territorial, registo de unidades e painéis agregados.
- Alertas, reconhecimento, escalonamento e recuperação após falha.
Cada fluxo deve ter caso de teste, pré-condições, dados sintéticos, resultado esperado, resultado observado, evidência e responsável.

## Resiliência e desempenho
- Definir SLOs e metas com base em capacidade real e perfil de uso; não inventar limites.
- Testar carga gradual, concorrência, consultas pesadas e limites de API.
- Testar backup e restauração, falha de fornecedor, perda de conectividade, repetição de pedidos e recuperação de filas.
- Confirmar que eventos e alertas não causam bloqueios nem tempestades de notificações.
- Medir latência, erros, saturação, filas, sincronização pendente e tempos de recuperação.
- Definir RPO/RTO aprovados pelo responsável institucional e demonstrar evidência de restauração.

## Processo de release
1. Congelar o âmbito da versão e identificar commit exacto.
2. Criar release candidate e registar migrações incluídas.
3. Executar testes automatizados e manuais em ambiente de teste autorizado.
4. Rever Security/Performance/Health Advisors e resolver ou aceitar formalmente cada achado.
5. Fazer revisão independente do SQL e do diff frontend/backend.
6. Aprovar plano de backup, rollback e comunicação.
7. Fazer deploy controlado, com monitorização e possibilidade de desactivação por feature flag.
8. Executar smoke tests e comparar métricas antes/depois.
9. Registar aprovação, incidentes e decisão de continuar ou reverter.

## Registo de evidências
Para cada teste ou achado guardar: OT, versão/commit, projecto e ambiente, data/hora UTC, executor, procedimento, resultado, artefacto/log, severidade, risco, responsável, prazo e estado. Remover ou mascarar dados pessoais e segredos.

## Critérios de bloqueio
- Ausência de backup recuperável ou teste de restauração.
- Falha de isolamento entre organizações/unidades/territórios.
- Acesso não autorizado a dados clínicos ou documentos.
- Função privilegiada sem justificação ou validação de autorização.
- Erro em fluxo crítico financeiro, clínico ou de farmácia.
- Migração sem revisão integral ou rollback praticável.
- Falta de monitorização, responsável de incidente ou plano de recuperação.
- Achado crítico/alto sem mitigação ou aceitação formal de risco.

## Estado conhecido em 18/12/2026
- Projecto oficial Supabase: `kpeoczaqxucumgunfweq`; PostgreSQL 17.11.
- 381 migrações foram reportadas no inventário anterior; a última observada era `ot019_event_ledger_write_protection_v1`. Confirmar novamente antes de qualquer release.
- Não há backup/ponto de recuperação recuperável confirmado.
- Não há ambiente Supabase de desenvolvimento confirmado; não criar branch com potencial custo sem aprovação.
- Foram identificadas 12 funções SECURITY DEFINER acessíveis a authenticated e sem EXECUTE por anon; a revisão de algumas cadeias internas e os testes negativos multi-organização continuam pendentes.
- A publicação Realtime estava vazia no inventário anterior.
- A PR #76 está em Draft e não foi merged; contém documentação de arquitectura, não implementação funcional.

## Decisão actual
**NÃO HOMOLOGADO PARA PRODUÇÃO.** Esta classificação reflecte evidência em falta, não uma conclusão de que todos os módulos estão inseguros. Reabrir a decisão apenas após recolha e validação dos artefactos acima.
