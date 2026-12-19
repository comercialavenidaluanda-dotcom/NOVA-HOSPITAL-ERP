# Relatório de reconciliação — RH, Psicologia e OT-032
**Data:** 2026-12-19  
**Repositório:** comercialavenidaluanda-dotcom/NOVA-HOSPITAL-ERP  
**Base de referência:** main / c762ebc8ae8dff2b09c1e5be796f019a14639953  
**Estado:** revisão estática; sem merge, sem deploy e sem execução de SQL no Supabase.

## 1. Estado das propostas

- PR #80 — `feat/ot-rh-psychology-production-workspaces`: aberto, Draft. Ficheiros funcionais RH, Psicologia e index.
- PR #81 — `feat/ot-rh-psychology-functional-workspaces`: aberto, Draft. Altera os mesmos três ficheiros.
- PR #82 — `ot-032-psychology-hr-integration`: aberto, Draft. Altera index e acrescenta duas migrações SQL.
- PR #79 — ledger/reconciliação de migrações: aberto, Draft. O seu conteúdo contém contagens históricas divergentes; não executar SQL arquivado automaticamente.
- PR #83 — checkpoint documental de reconciliação: aberto, Draft, criado nesta sessão.

## 2. Conflito entre #80 e #81

A comparação GitHub confirma que as branches #80 e #81 divergiram: 11 commits exclusivos de cada lado, com a mesma base de merge (main). Ambas alteram `human-resources-module.js`, `psychology-module.js` e `index.html`. Não são variantes que possam ser integradas em sequência sem reconciliação.

Leitura dos ficheiros:
- RH #80: 15.450 caracteres; RH #81: 11.095. Ambos consultam `hospital.professionals`, `hospital.facilities` e `hospital.departments`; não existe neste código um modelo completo de RH (contratos, processos individuais, férias, assiduidade, remunerações e avaliações).
- Psicologia #80: 35.588 caracteres; #81: 25.737. Ambas usam `psychology` e dependências `core`/`hospital`. #80 inclui integração de responsáveis/encarregados (`patient_guardians`) e mantém planos, sessões e consentimentos; #81 não inclui a tabela `patient_guardians` na lista de dependências e tem uma implementação mais curta.
- #80 contém mais cobertura funcional de Psicologia; #81 não deve substituir #80 sem recuperar as partes em falta e verificar os eventos/formulários.
- Os dois index.html são snapshots grandes e divergentes. Não copiar um index inteiro para main: reconciliar apenas as alterações localizadas de carregamento dos módulos, renderizadores e navegação.

**Orientação:** #80 é a melhor base funcional provisória para Psicologia, mas não está aprovado para merge. Nenhuma das duas propostas resolve RH como módulo autónomo completo.

## 3. Revisão de #82

### Migração `ot_032_expose_psychology_schema.sql`
Executa `ALTER ROLE authenticator SET pgrst.db_schemas = 'public,graphql_public,storage,clinical,core,documents,fiscal,hospital,patient,pharmacy,psychology'` e recarrega a configuração PostgREST.

**Bloqueio:** esta instrução substitui a lista completa de schemas expostos. Antes de aplicar, é obrigatório comparar com a configuração actual do projecto e confirmar todos os schemas necessários. A lista proposta pode retirar exposição a outros schemas funcionais que não estejam nela. Não executar até essa verificação.

### Migração `ot_032_hr_document_templates.sql`
Insere seis modelos documentais administrativos por organização, usando `NOT EXISTS` para evitar duplicação por organização/código. Não altera nem apaga modelos existentes.

**Validação pendente:** confirmar constraints, permissões e compatibilidade do motor documental, códigos já existentes e se os campos esperados são suportados. A migração cria modelos documentais; não cria por si só o módulo RH nem os respectivos registos operacionais.

## 4. Reconciliação de migrações (#79)

O PR #79 declara 381 registos remotos, 101 ficheiros na main e apenas 41 correspondências exactas por versão/nome. Estes números são evidência do snapshot de 18/12, não uma autorização para executar ficheiros do arquivo. É necessária reconciliação por versão, nome e hash, com revisão do conteúdo e prova de backup antes de qualquer alteração.

## 5. Decisão técnica

1. Não fazer merge de #80, #81 ou #82 nesta fase.
2. Usar #80 como referência funcional de Psicologia, recuperar explicitamente qualquer melhoria exclusiva de #81 e validar o index por blocos pequenos.
3. Separar o trabalho RH em duas camadas: directório de profissionais existente e verdadeiro módulo de RH com tabelas, permissões, documentos e fluxos próprios. Não simular RH completo usando apenas `hospital.professionals`.
4. Rever a configuração PostgREST actual antes de propor uma migração corrigida para #82.
5. Testar em ambiente controlado: carregamento de scripts, acesso por organização/unidade, RLS, criação/leitura/actualização, documentos e PDF, permissões e regressões dos módulos existentes.
6. Só depois criar um PR consolidado, manter Draft até os testes passarem e obter aprovação explícita antes de integrar em main ou aplicar migrações.

## 6. Salvaguardas desta revisão

Nenhuma alteração foi feita em main, Supabase ou Vercel. Não houve merge, deploy, aplicação de migrações, eliminação de branches ou alteração de dados. Esta revisão é estática e não certifica o funcionamento em runtime.
