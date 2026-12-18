# NOVA HOSPITAL ERP — Reconciliação viva do histórico de migrações

**Data:** 2026-12-18  
**Supabase:** `kpeoczaqxucumgunfweq`  
**Repositório:** `comercialavenidaluanda-dotcom/NOVA-HOSPITAL-ERP`  
**Base de comparação GitHub:** `main`  
**Branch de arquivo consultada:** `recovery/supabase-migration-ledger-20261207`

## Resultado da leitura actual

- Registos no histórico remoto Supabase: **381**.
- Ficheiros SQL em `supabase/migrations/` na `main`: **101**.
- Correspondências exactas (versão + nome) entre Supabase e `main`: **41**.
- Mesmo nome, versão diferente entre Supabase e `main`: **56**.
- Registos Supabase sem ficheiro correspondente por nome na `main`: **284**.
- Ficheiros na `main` sem registo remoto equivalente por nome: **4**.

## Arquivo histórico existente

A branch `recovery/supabase-migration-ledger-20261207` contém:
- **82** ficheiros SQL em `recovery/migration-ledger/sql-archive/`.
- **56** ficheiros SQL em `supabase/migrations/` nessa branch (snapshot anterior da árvore activa).
- **82** dos registos remotos actuais têm um ficheiro no arquivo com versão e nome correspondentes exactamente: **82**.

O README do arquivo histórico declara que o export estava incompleto no checkpoint de 2026-12-07: 82 de 237 registos não exactos tinham sido exportados. O histórico remoto actual tem 381 registos, pelo que o arquivo antigo não deve ser tratado como completo para o estado actual.

## Ficheiros na main sem correspondência por nome no ledger

- `20261127061500_finance_customer_search_security_invoker_v1.sql`
- `20261127062000_finance_correction_drafts_v1.sql`
- `20261127062500_finance_correction_issue_v1.sql`
- `20261129140000_ot005_nursing_care_plan_tenant_scope_hardening.sql`

Não aplicar estes ficheiros novamente. A ausência de correspondência nominal não prova que o SQL não tenha sido aplicado sob outro nome/versão.

## Interpretação e limitações

1. A comparação de versão/nome identifica divergências de catálogo, não prova equivalência ou diferença do SQL.
2. Os 56 casos de versão divergente exigem comparação do conteúdo SQL original antes de qualquer renomeação.
3. Os 284 registos sem ficheiro por nome na `main` não devem ser reconstruídos por suposição.
4. O arquivo histórico recupera 82 pares exactos, mas não contém os corpos SQL dos restantes registos remotos.
5. O manifesto histórico contém metadados e MD5 do payload; não substitui a comparação de conteúdo nem um checksum SHA-256 do ficheiro exportado.
6. A listagem actual de migrações Supabase fornece versão e nome, não o conteúdo integral de cada `statements` payload. A exportação dos restantes corpos SQL exige uma fonte autorizada que exponha esses payloads.

## Acções executadas

- Apenas leitura de metadados do Supabase e da árvore/ficheiros GitHub.
- Nenhuma migração aplicada, revertida ou renumerada.
- Nenhuma alteração de schema ou dados Supabase.
- Nenhum merge na `main`.
- Nenhuma publicação Vercel.
- Nenhum backup foi declarado como confirmado nesta etapa.

## Próximas acções obrigatórias antes de sincronizar

1. Exportar os `statements` originais dos registos remotos em falta, preservando bytes e metadados.
2. Comparar os 56 pares de versão divergente por conteúdo.
3. Rever os quatro ficheiros exclusivos da `main` contra os objectos e funções existentes no Supabase.
4. Produzir inventário completo com SHA-256 calculado sobre cada SQL recuperado.
5. Confirmar backup/ponto de recuperação recuperável e obter revisão técnica independente antes de qualquer alteração remota.
6. Manter toda a recuperação em arquivo e revisão por Pull Request; não executar replay automático.

**Estado:** reconciliação documental em curso; bloqueada para aplicação/sincronização de migrações.


## Actualização após recuperação dos payloads — 2026-12-18

Foi possível consultar, em modo apenas de leitura, a coluna `statements` do ledger `supabase_migrations.schema_migrations` no projecto correcto e exportar os **299 payloads SQL** que ainda não estavam nos 82 ficheiros SQL individuais do arquivo histórico.

- 82 migrações preservadas como ficheiros `.sql` individuais.
- 299 migrações preservadas no ficheiro `recovery/migration-ledger/sql-archive/remote-statements-export-2026-12-18.jsonl`, uma linha JSON por migração, mantendo `version`, `name` e o array original `statements`.
- Total preservado: **381 de 381 payloads do ledger actual**.
- O bundle tem 1 661 634 caracteres e foi validado por leitura posterior; contém 299 registos.

### Comparação de conteúdo dos 56 pares com versão divergente

Comparação exacta entre o SQL remoto arquivado e o ficheiro correspondente na `main`:

- **25** pares: conteúdo SQL exactamente igual.
- **2** pares: conteúdo igual após remover apenas espaços em branco no início/fim.
- **29** pares: conteúdo SQL diferente, mesmo tendo o mesmo nome.

Conclusão: a divergência de versão não é apenas renumeração em todos os casos. Os 29 pares com conteúdo diferente exigem revisão individual; não renomear nem substituir automaticamente. Os dois pares com diferença apenas de espaços devem ser tratados como equivalentes de conteúdo, mantendo-se a versão original do ledger no arquivo.

### Estado actualizado

- Os 381 payloads originais do ledger estão preservados no branch de auditoria.
- A recuperação é arquivo histórico, não uma instrução de replay.
- Os quatro ficheiros exclusivos da `main` continuam sem correspondência nominal no ledger; não foram aplicados.
- SHA-256 por ficheiro, análise dos quatro ficheiros exclusivos, validação de backup recuperável e revisão independente continuam pendentes.
- Não houve qualquer escrita no Supabase, merge na `main` ou deploy Vercel.


### Análise dos quatro ficheiros exclusivos da main

Foi feita comparação de conteúdo contra os 381 payloads SQL preservados e uma consulta read-only ao catálogo PostgreSQL:

- `20261129140000_ot005_nursing_care_plan_tenant_scope_hardening.sql`: o conteúdo corresponde, após remover whitespace exterior, ao payload remoto `20261129140310_ot005_nursing_care_plan_tenant_scope_hardening_v1`. É uma duplicação/alias de nome e versão, não deve ser reaplicada.
- Os três ficheiros financeiros (`finance_customer_search_security_invoker`, `finance_correction_drafts`, `finance_correction_issue`) não têm correspondência exacta nem após remoção de whitespace em nenhum dos 381 payloads do ledger.
- Apesar disso, o catálogo vivo confirma que os efeitos/objetos principais desses ficheiros estão presentes: funções de pesquisa interna e RPC pública, colunas e constraints de documentos de correcção, função interna de finalização e políticas de enfermagem. Isto não prova que os três ficheiros da `main` tenham sido executados exactamente como estão; apenas confirma que os objectos existem no estado actual.

**Decisão de segurança:** manter os quatro ficheiros sem replay. Para os três financeiros, comparar definições actuais (`pg_get_functiondef`), constraints e permissões com o SQL da `main` antes de classificar a origem como resolvida.
