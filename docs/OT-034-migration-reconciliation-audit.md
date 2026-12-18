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


## Revisão de sobreposições e dependências dos PRs — 2026-12-18

Foi feita leitura dos metadados, listas de ficheiros alterados e patches dos PRs #65, #73, #74, #75 e #58. Não foram executados testes de integração nem migrações.

### Relação entre branches e PRs

| PR | Branch de origem | Branch base | Estado |
|---|---|---|---|
| #65 | `feat/ot020-general-warehouse-foundation` | `main` | Draft; mergeable reportado como true |
| #73 | `fix/ot020b-stocktaking-rebased` | `fix/ot020a-operations-rebased` | Draft; mergeable reportado como false |
| #74 | `fix/ot020c-documents-rebased` | `fix/ot020b-stocktaking-rebased` | Draft; mergeable reportado como true |
| #75 | `fix/ot020d-procurement-integration-rebased` | `fix/ot020c-documents-rebased` | Draft; mergeable reportado como true |
| #58 | `fix/ot014-ot015-operational-workflows` | `main` | Draft; mergeable reportado como true |

**Atenção:** #73, #74 e #75 formam uma cadeia de branches cuja base é a branch OT-020A rebased `fix/ot020a-operations-rebased`; o PR #65 usa outra branch OT-020A, `feat/ot020-general-warehouse-foundation`. Portanto, #65 não é automaticamente a base da cadeia rebased. É necessário comparar as duas implementações OT-020A antes de decidir qual linha de desenvolvimento consolidar.

### Sobreposições de ficheiros confirmadas

- `general-warehouse-module.js` é alterado pelos quatro PRs OT-020 (#65, #73, #74 e #75).
- `index.html` é alterado pelos PRs #65 e #74.
- O PR #75 também altera `procurement-module.js` e acrescenta três documentos de auditoria/integração.
- O PR #58 é separado de OT-020: altera `maintenance-helpdesk-module.js`, documentação de homologação e uma migração SQL própria.

Não integrar estes PRs individualmente em `main` sem consolidar os ficheiros partilhados. Em particular, o merge isolado do #65 seguido de #73/#74/#75 pode não respeitar a ancestralidade real das branches e criar uma combinação diferente da cadeia rebased.

### Revisão funcional e de segurança — observações estáticas

**OT-020A / PR #65**
- Introduz catálogo, categorias, localizações, lotes, movimentos, requisições e ligação de recepções de compras ao Armazém Geral.
- A interface usa RPCs para criação de artigo/localização, classificação de linha e recepção de stock; a criação de categoria é feita por INSERT directo e depende integralmente de RLS e constraints.
- A migração inclui funções SECURITY DEFINER, triggers e alterações a `procurement_order_items`. Exige inventário de grants, search_path, validações de organização/unidade e revisão de todas as funções privilegiadas antes de aplicação.
- A migração OT-020 de optimização RLS substitui políticas existentes com DROP/CREATE. Não aplicar sem comparar as expressões efectivas de USING/WITH CHECK e testar utilizadores de instituições/unidades diferentes.

**OT-020B / PR #73**
- Acrescenta contagens físicas, revisão/aprovação e aplicação de ajustes, transferências, requisições, devoluções e quarentena.
- O código da interface gera chaves de idempotência com `crypto.randomUUID()` para várias operações. A unicidade e a persistência dessas chaves têm de ser confirmadas no SQL, incluindo o comportamento quando o utilizador repete uma operação após timeout.
- O PR #73 reporta `mergeable=false`; requer resolução de base/conflito antes de qualquer integração.

**OT-020C / PR #74**
- Acrescenta emissão de documentos do Armazém Geral através de `A.issueDocument`, com validação da resposta do motor documental.
- A migração declara dependência de permissões OT-020A/OT-020B. A ordem de execução é, portanto, dependente das migrações anteriores e não deve ser alterada.
- A alteração ao `index.html` amplia categorias disponíveis no selector de documentos; verificar que o motor documental e as permissões correspondentes existem na versão de destino.

**OT-020D / PR #75**
- Acrescenta idempotência na recepção de compras por referência normalizada da guia de remessa e valida o conteúdo das repetições.
- A migração cria índice único e substitui políticas de recepção/itens de recepção e actualização de linhas de encomenda. O comentário inicial afirma que não existem linhas prévias, mas essa afirmação deve ser reconfirmada directamente no ambiente-alvo antes de criar o índice.
- O próprio documento de auditoria do PR reconhece que os fluxos de recepção da Farmácia e Diagnóstico ainda carecem de mapeamento, revisão de RLS e idempotência. Não ligar estes domínios ao Armazém Geral nem duplicar inventários sem concluir essa auditoria.
- Validar concorrência e repetição de recepções, payloads diferentes com a mesma referência, rollback integral e isolamento por organização/unidade.

**OT-014/OT-015 / PR #58**
- Acrescenta validação de transições de ordens de trabalho e tickets por triggers SECURITY INVOKER, com search_path vazio e RLS como fronteira de autorização.
- A migração contém `DROP TRIGGER IF EXISTS` antes de criar os triggers. Embora seja um padrão de substituição, exige confirmar nomes e definições dos triggers existentes para evitar substituir uma regra já instalada.
- A documentação do PR declara expressamente que os casos de teste ainda não foram executados com utilizadores autenticados; não considerar homologado.
- Testar perfis distintos: solicitante, técnico atribuído, gestor e validador independente; verificar transições permitidas e recusadas, timestamps, mensagens internas e acesso entre unidades.

### Estado de validação

- Revisão de metadados, ficheiros e patches: concluída para os cinco PRs acima.
- Sobreposições de ficheiros: confirmadas.
- Análise estática preliminar dos pontos de risco: concluída.
- Verificação de sintaxe JavaScript em ambiente Node: ainda não executada.
- Testes de integração, RLS, isolamento institucional e rollback: não executados.
- Backup/ponto de recuperação verificável: continua por confirmar.
- Aplicação de migrações, merge para `main` e deploy: não realizados.

### Decisão técnica

1. Manter #65, #73, #74, #75 e #58 em Draft.
2. Não fazer merge do #65 isoladamente enquanto a linha OT-020A rebased que serve de base a #73 não for comparada.
3. Consolidar OT-020A/B/C/D numa única sequência coerente, preservando a ordem A → B → C → D e removendo duplicações de ficheiros, sem apagar funcionalidades.
4. Tratar OT-014/OT-015 num fluxo de homologação separado.
5. Não aplicar SQL em produção até existir backup confirmado, validação integral de SQL, ensaios em ambiente isolado e autorização específica.


## Correcção da cadeia OT-020 e verificação dos checks — 2026-12-18

A consulta detalhada aos metadados dos PRs confirmou a cadeia exacta e corrige a referência anterior à extensão de requisições/transferências:

| PR | Branch head | Branch base | Mergeability actual |
|---|---|---|---|
| #65 | `feat/ot020-general-warehouse-foundation` | `main` | true |
| #72 | `fix/ot020a-operations-rebased` | `feat/ot020-general-warehouse-foundation` | true |
| #73 | `fix/ot020b-stocktaking-rebased` | `fix/ot020a-operations-rebased` | false no estado devolvido nesta consulta |
| #74 | `fix/ot020c-documents-rebased` | `fix/ot020b-stocktaking-rebased` | true |
| #75 | `fix/ot020d-procurement-integration-rebased` | `fix/ot020c-documents-rebased` | true |

O PR #72 é a versão rebased da extensão de requisições e transferências (o PR anterior #66 foi fechado). O PR #73 depende do #72; o #74 depende do #73; e o #75 depende do #74. O PR #65 é a fundação da cadeia.

### Ficheiros por PR (lista actual)

- #65: workflow de validação estática, `general-warehouse-module.js`, `index.html`, migração de fundação e migração de optimização de RLS de Procurement.
- #72: `general-warehouse-module.js`, migração de requisições/transferências e migração de hardening da idempotência de saída.
- #73: `general-warehouse-module.js` e migração de inventário físico/ajustes.
- #74: `general-warehouse-module.js`, `index.html` e migração de modelos documentais.
- #75: três documentos de integração/auditoria, `general-warehouse-module.js`, `procurement-module.js` e migração de idempotência/escopo de recepções.

### CI e previews

A consulta aos commits actuais encontrou:
- #65: workflow `OT-020 static validation` concluído com sucesso; job `JavaScript syntax check` concluído com sucesso.
- #72: workflow `OT-020 static validation` concluído com sucesso; job `JavaScript syntax check` concluído com sucesso.
- #73: **sem workflow run associado ao SHA actual** `39dd9bcb42d9767fe6ef7c1c55e3e673430a2dec`. Existe comentário anterior a reportar sucesso para outro SHA, mas esse resultado não valida o commit actual. O status Vercel está success, o que só confirma o preview/build, não a sintaxe/CI.
- #74: workflow `OT-020 static validation` concluído com sucesso; job `JavaScript syntax check` concluído com sucesso.
- #75: workflow `OT-020 static validation` concluído com sucesso; job `JavaScript syntax check` concluído com sucesso.

Os cinco previews Vercel reportaram status success nos commits consultados. Isso não prova execução de SQL, funcionamento de RPCs, RLS, isolamento multi-instituição, nem comportamento no browser com sessões autenticadas.

### Gate de Supabase confirmado nos comentários do PR #65

A revisão read-only mais recente documentada no PR #65 informa que as sete tabelas `general_stock_*` ainda não existem no Supabase oficial. Logo, a fundação OT-020A não está instalada no projecto de produção, apesar de os previews estarem READY e dos checks JavaScript terem sucesso. Não iniciar a homologação funcional de #72–#75 contra produção nem assumir que a cadeia está disponível.

O PR #75 documenta também que a fila de reconciliação é apenas de acompanhamento: não efectua ainda recepções transaccionais em Farmácia/Diagnóstico, criação de activos no Património ou lançamentos contabilísticos. A migração de idempotência de recepção existente no branch deve ser revista como alteração à recepção de Compras central, não confundida com os adaptadores de domínio que continuam pendentes.

### Decisão actualizada

- A cadeia correcta é #65 → #72 → #73 → #74 → #75.
- O #73 necessita de novo check CI no SHA actual e de resolver/confirmar a condição de mergeability reportada.
- Não há evidência de instalação da OT-020A no Supabase oficial; manter todas as migrações bloqueadas.
- Não considerar OT-020D integração transaccional completa dos domínios destino.
- Manter os cinco PRs em Draft e não fazer merge nem deploy de produção.
