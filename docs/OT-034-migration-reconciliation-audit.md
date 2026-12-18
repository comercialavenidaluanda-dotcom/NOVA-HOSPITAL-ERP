# OT-034 — Auditoria de integração e reconciliação de migrações

Data da verificação: 2026-12-18
Branch de auditoria: `audit/ot-034-migration-reconciliation`
Branch de destino: `main`
Project Supabase: `kpeoczaqxucumgunfweq`
Política de publicação: revisão obrigatória.

## Âmbito

Verificação de leitura do histórico de migrações do Supabase, dos ficheiros SQL versionados no GitHub e dos pontos de integração com Vercel. Não foram executadas migrações, alterações de esquema, alterações de políticas, alterações de variáveis de ambiente ou publicações.

## Resultados confirmados

- Supabase reporta 381 registos de migração.
- A árvore Git da branch `main` contém 101 ficheiros SQL em `supabase/migrations/`.
- 97 nomes de migração coincidem entre o histórico Supabase e os nomes dos ficheiros GitHub.
- Apenas 41 desses 97 nomes coincidem também no identificador temporal (prefixo de 14 dígitos).
- 56 nomes coincidem, mas apresentam identificadores temporais diferentes.
- 284 registos do histórico Supabase não têm ficheiro com nome correspondente na árvore GitHub actual.
- 4 ficheiros SQL no GitHub não têm nome correspondente no histórico de migrações consultado.
- A árvore actual não contém `.github/workflows/` nem `supabase/config.toml`.
- A API de GitHub não permitiu ler as regras de protecção de `main` (403 Resource not accessible by integration). A protecção da branch permanece por confirmar.
- O deploy de produção consultado na Vercel está READY, associado à branch `main` e ao commit `c762ebc8ae8dff2b09c1e5be796f019a14639953`.
- O Supabase reporta uma branch de desenvolvimento chamada `main`, com preview activo e sem dados. Este nome não prova, por si só, que exista sincronização de migrações com a branch GitHub.

## Interpretação e riscos

A contagem de registos de migração não equivale à quantidade de ficheiros recuperáveis. O histórico do Supabase guarda metadados de execução; a listagem consultada não fornece o conteúdo SQL original. Não se deve reconstruir automaticamente SQL em falta apenas a partir dos nomes.

As diferenças temporais podem reflectir renomeações, reaplicações, migrações registadas com versões diferentes ou ficheiros alterados. Cada caso necessita de comparação do conteúdo e do estado real do esquema antes de qualquer reconciliação.

## Plano de reconciliação seguro

1. Obter uma cópia de segurança verificável ou ponto de recuperação do projecto de produção.
2. Recolher os ficheiros SQL originais em falta a partir de histórico Git, artefactos de CI, cópias locais ou arquivo de versões.
3. Comparar conteúdo SQL e efeitos de cada migração, não apenas os nomes.
4. Classificar os 56 casos com versão divergente e os 4 ficheiros sem correspondência.
5. Preparar um manifesto de reconciliação e validar a sequência numa base de dados de teste isolada.
6. Só depois de revisão humana, preparar PRs e eventual aplicação controlada.
7. Configurar CI de validação e protecção da branch `main`; não aplicar migrações automaticamente em produção.

## Bloqueios antes de alterações

- Não foi confirmada uma cópia de segurança/ponto de recuperação.
- O conteúdo SQL dos 284 registos sem ficheiro correspondente não foi recuperado.
- A protecção da branch `main` não pôde ser consultada pela integração actual.
- Não existe workflow de GitHub Actions na árvore auditada.
- A existência e a configuração de um ambiente Supabase de homologação ainda carecem de validação operacional.

## Estado

**Auditoria de leitura concluída; reconciliação ainda não executada.**

Esta documentação não altera a base de dados, não aplica SQL e não modifica a branch `main`. O PR deve permanecer em rascunho até existir evidência suficiente para fechar os bloqueios acima.


## Recuperação adicional em branches de funcionalidades — 2026-12-18

Foi identificada uma branch de funcionalidades chamada `feat/ot020-general-warehouse-foundation`, cujo tree contém 103 ficheiros SQL. Em comparação com a árvore da branch `main` consultada nesta auditoria (101 ficheiros), foram encontrados dois ficheiros adicionais:

- `20261217120000_ot020a_general_stock_foundation.sql` — SHA do blob: `7297ec59750f37ff2039b342d7b6ecb5f1b16aab`.
- `20261218200000_ot020_procurement_rls_initplan_fix.sql` — SHA do blob: `9ce2a897c0bb3387171a86a3b310a28c75de1e20`.

Os dois ficheiros foram recuperados e lidos directamente do GitHub. Não foram copiados para `main`, não foram aplicados no Supabase e não foram publicados.

### Revisão preliminar dos riscos

- A migração OT-020A é extensa e cria estruturas de stock geral, funções, permissões, triggers e integração com linhas de compras. Inclui operações como `DROP TRIGGER IF EXISTS` e adição de constraints sem guarda de existência; requer validação contra o esquema real e contra migrações anteriores antes de execução.
- A migração de optimização RLS OT-020 contém `DROP POLICY` seguido de `CREATE POLICY` em várias políticas de procurement. Embora declare preservar semântica, isso tem impacto directo no controlo de acesso e exige comparação formal das expressões antigas e novas e testes de isolamento institucional.
- A tentativa de voltar a consultar o histórico de migrações do projecto Supabase através da integração foi recusada por falta de permissão (`MCP error -32600: You do not have permission to perform this action`). Assim, ainda não foi possível confirmar se estes dois identificadores já constam do histórico de execução.

### Decisão

Os dois ficheiros são **candidatos recuperados**, não migrações aprovadas. Permanecem bloqueados até confirmação de backup, leitura do histórico Supabase, comparação com o esquema actual e ensaios em ambiente isolado.


## Inventário de branches e PRs relacionados — 2026-12-18

A pesquisa de branches encontrou trabalho adicional do Armazém Geral distribuído por branches separadas. Foram localizados os seguintes PRs:

| PR | Conteúdo | Estado observado |
|---|---|---|
| #65 | OT-020A — catálogo, localizações e recepção | Aberto, Draft |
| #73 | OT-020B — inventário físico e ajustes (rebased) | Aberto, Draft; mergeability não confirmada |
| #74 | OT-020C — documentos PDF do Armazém Geral (rebased) | Aberto, Draft |
| #75 | OT-020D — integração/reconciliação de compras (rebased) | Aberto, Draft |

Foram também localizados PRs anteriores #67, #68 e #69, fechados e em Draft, bem como branches de trabalho para OT-020A/B/C/D. Os PRs rebased devem ser tratados como candidatos de continuação; não presumir que estejam prontos para integração apenas por estarem abertos.

Foi identificado o PR #58 para OT-014/OT-015 (Manutenção e Helpdesk), aberto em Draft, com alterações de interface e migração preparada, mas não aplicada ao Supabase. O PR #51 contém trabalho de base e interface para os mesmos módulos e também permanece em Draft. Estes elementos demonstram que há trabalho versionado fora da `main`; não demonstram que esteja operacional em produção.

### Próxima sequência segura

1. Comparar os PRs OT-020A/B/C/D e detectar ficheiros repetidos, dependências e alterações divergentes ao mesmo módulo.
2. Verificar a árvore completa e o estado dos workflows de validação em cada branch antes de propor uma integração consolidada.
3. Fazer revisão SQL e de RLS, com prioridade às migrações OT-020A e OT-020 de optimização de políticas.
4. Recuperar e validar as migrações OT-014/OT-015 separadamente, sem misturar com OT-020.
5. Manter todos os PRs em Draft até validação funcional e segurança num ambiente isolado.
