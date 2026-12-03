# NOVA HOSPITAL ERP — Auditoria de prontidão para produção

**Data:** 2026-12-03  
**Repositório:** `comercialavenidaluanda-dotcom/NOVA-HOSPITAL-ERP` (`main`)  
**Supabase:** `kpeoczaqxucumgunfweq`  
**Vercel:** `nova-hospital-erp`

## Decisão executiva

**Estado: NÃO AUTORIZADO PARA PRODUÇÃO CLÍNICA/FISCAL.**  
A aplicação tem uma publicação Vercel em estado `READY` e a base Supabase está `ACTIVE_HEALTHY`, mas estes estados confirmam disponibilidade técnica dos serviços, não certificação, segurança operacional completa nem validação clínica/fiscal.

Não activar emissão fiscal de produção, não introduzir dados clínicos reais e não declarar o ERP certificado enquanto os bloqueios abaixo não forem fechados.

## Evidência verificada

### Plataforma e publicação
- Supabase PostgreSQL 17.11, estado `ACTIVE_HEALTHY`.
- Vercel: deployment de produção `READY`, commit `d2bd205a012733832a73b109d4329aa18f10fa28`.
- Domínio associado: `nova-hospital-erp.vercel.app`.
- A aplicação utiliza URL Supabase e chave pública `sb_publishable_` no cliente. Não foi encontrado `service_role` nem `SUPABASE_SERVICE_ROLE_KEY` no HTML consultado.
- A listagem de variáveis de ambiente do projecto Vercel não devolveu variáveis configuradas. A chave pública está actualmente incorporada no HTML; não é uma chave privilegiada, mas a configuração deve ser documentada e revista.

### Base de dados e migrações
- 244 migrações registadas como aplicadas no Supabase.
- 41 ficheiros SQL encontrados em `supabase/migrations` na branch `main`.
- Foram inspeccionadas `main` e 14 branches com directório de migrações acessível; duas branches adicionais não tinham esse directório.
- Foram encontrados 50 ficheiros SQL distintos no total entre as branches inspeccionadas (41 em `main` e 9 adicionais noutras branches).
- 37 nomes de migração correspondem exactamente na branch `main`; 41 correspondem quando também se consideram as branches inspeccionadas.
- 203 migrações aplicadas continuam sem ficheiro SQL correspondente por nome nas branches inspeccionadas. Isto não prova perda do SQL original: é uma lacuna de rastreabilidade que exige recuperação a partir de commits ou backups.
- Os nove ficheiros adicionais encontrados noutras branches foram recuperados para leitura, mas não foram copiados para `main` nem aplicados novamente.
- Reconciliação inicial dos nove ficheiros: quatro têm migração aplicada com o mesmo nome lógico (`seed_30_hospital_services_pilot_catalog`, `finance_invoice_series_type_alignment`, `ot005_nursing_fluid_balance_v1` e `finance_invoice_customer_search_scoped`). Nos restantes, a base já contém funções/estruturas relacionadas — incluindo transferência e alta de internamento, destinatários de passagem de turno, lista de espera de camas e recibos de documentos de transferência. A equivalência funcional exacta dos SQL históricos ainda exige comparação de definições, políticas, triggers e grants; não se deve presumir que a simples existência de objectos significa equivalência completa.
- A configuração fiscal activa foi consultada: regime `EXCLUSAO`, ambiente `homologation`, estado `pending_certification`; credenciais e chaves de assinatura não configuradas e referências de validação/certificado vazias.
- 135 tabelas funcionais analisadas com RLS activo; 83 também têm FORCE ROW LEVEL SECURITY.
- Cinco tabelas internas têm RLS sem políticas explícitas. A consulta de privilégios confirmou que `anon` e `authenticated` não têm privilégios directos de leitura/escrita nessas tabelas. Manter este desenho até revisão dos RPCs que as utilizam.
- Os dois buckets de Storage identificados (`organization-assets` e `patient-photos`) são privados.

### Segurança Supabase
- Security Advisor: nenhum finding crítico no momento da consulta.
- Protecção contra palavras-passe comprometidas está desactivada.
- Cinco funções `SECURITY DEFINER` expostas a `authenticated` foram assinaladas pelo linter. As funções verificadas rejeitam chamadas sem sessão e validam permissões/escopo de organização; não revogar execução nem mudar para `SECURITY INVOKER` sem testes de regressão e substituição dos fluxos que dependem delas.
- Existem avisos de políticas permissivas sobrepostas e índices de chaves estrangeiras sem índice. Rever por prioridade, sem consolidação automática.

### Revisão das funções privilegiadas e alergias

- As cinco funções públicas `SECURITY DEFINER` assinaladas foram inspeccionadas directamente na base de dados.
- As cinco têm `search_path` fixo; nenhuma permite execução a `anon`; todas permitem execução a `authenticated`. As funções de transferência de farmácia verificam sessão, permissão organizacional e acesso à unidade/departamento adequado a cada etapa (origem para expedição, destino para recepção, ambos os locais para criação/listagem).
- O fluxo de alergias usa também funções internas `SECURITY DEFINER` (`patient.register_patient_allergy` e `patient.update_patient_allergy_status`). Estas verificam sessão, permissão `clinical.write` e associação do paciente à organização. A política RLS da tabela `patient.allergies` também é baseada na permissão organizacional.
- O registo central de pacientes não tem campos directos de unidade/departamento. Assim, o âmbito organizacional do acesso às alergias pode ser uma decisão clínica deliberada, mas deve ser formalmente confirmado pelo responsável clínico e testado com perfis de diferentes unidades/departamentos. Não alterei políticas nem funções nesta revisão.
- A função de consulta de capacidade `api_can_manage_patient_allergies` é usada pelo interface para apresentar acções de alergias; a autorização efectiva continua a ser validada no servidor pelas funções de escrita.

### Dados e fiscalidade
- A base contém 3 utilizadores Auth, 1 organização, 2 memberships, 43 registos no inventário de dados de teste e 1 execução de teste.
- O runtime fiscal está em `homologation`, com estado `not_registered`.
- Nome legal do produtor e NIF não estão configurados no runtime.
- Credenciais do produtor e chave de assinatura não estão configuradas.
- Número de validação e referência de certificado não estão presentes.
- Portanto, a emissão fiscal em produção deve permanecer bloqueada. A homologação e a validação aplicável pela AGT têm de ser concluídas antes de qualquer emissão real.

## Bloqueios para entrada em produção

1. **Rastreabilidade de base de dados:** recuperar/versionar SQL original das migrações em falta, comparar esquema, funções, triggers, políticas e grants; nunca reaplicar migrações já aplicadas.
2. **Autenticação:** activar protecção contra palavras-passe comprometidas; validar recuperação de palavra-passe, confirmação de email, expiração/revogação de sessão, MFA para perfis privilegiados e processo de saída de colaboradores.
3. **Autorização multi-instituição:** testes negativos de isolamento entre organizações, unidades, departamentos e perfis para leitura, criação, alteração, exportação e Storage.
4. **Funções privilegiadas:** revisão de cada `SECURITY DEFINER`, `search_path`, validação de identidade, permissões, escopo do tenant e privilégios EXECUTE.
5. **Backups e recuperação:** confirmar política/PITR disponível no plano, retenção, exportação independente e realizar exercício documentado de restauro.
6. **Testes funcionais:** testes ponta-a-ponta com dados exclusivamente sintéticos para registo de paciente, recepção, urgência, internamento, camas, enfermagem/MAR, farmácia/lotes, cirurgia, maternidade, diagnóstico, documentos, facturação, caixa, contabilidade, permissões e auditoria.
7. **Fiscalidade Angola:** manter homologação; completar identificação do produtor, documentação, testes de comunicação/assinatura e validação AGT antes de produção.
8. **Operação:** monitorização e alertas, logs sem dados clínicos desnecessários, política de retenção, plano de incidentes, suporte, formação, perfis e procedimentos de contingência.
9. **Conformidade:** validação jurídica/regulatória local, privacidade, consentimentos, retenção e acesso a dados de saúde, bem como validação clínica dos fluxos por responsáveis habilitados.
10. **Publicação:** criar ambiente de homologação isolado, executar testes de aceitação e só promover uma versão aprovada, com plano de rollback e janela de manutenção.

## Sequência de execução recomendada

- Fase A — preservar estado actual, inventariar e recuperar migrações históricas.
- Fase B — fechar autenticação, autorização, RLS, Storage e funções privilegiadas.
- Fase C — executar testes de regressão e de isolamento multi-tenant com dados sintéticos.
- Fase D — validar backups/restauro, monitorização, contingência e operação.
- Fase E — concluir homologação clínica e fiscal, incluindo AGT.
- Fase F — aprovação formal e promoção controlada para produção.

## Regra de segurança

Todas as correcções devem ser incrementais, versionadas, reversíveis e verificadas. Não apagar nem substituir estruturas existentes, não executar limpeza de dados de teste sem pré-visualização e aprovação, e não activar emissão fiscal real nesta fase.
