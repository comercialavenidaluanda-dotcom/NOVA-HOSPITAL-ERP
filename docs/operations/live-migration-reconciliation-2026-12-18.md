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
