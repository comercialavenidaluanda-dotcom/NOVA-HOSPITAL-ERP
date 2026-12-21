# NOVA HOSPITAL ERP — Addendum de reconciliação de migrações

**Data:** 2026-12-21  
**Projecto Supabase:** `kpeoczaqxucumgunfweq`  
**Repositório:** `comercialavenidaluanda-dotcom/NOVA-HOSPITAL-ERP`  
**Branch de recuperação:** `recovery/migration-ledger-2026-12-21`

## Resultado da preservação do ledger

Foi criada uma branch de recuperação independente, sem alterar `main`, o projecto Supabase de produção ou a publicação Vercel.

- 383 registos de migração consultados no ledger remoto.
- 84 ficheiros SQL individuais preservados no arquivo (82 já existentes + 2 payloads remotos mais recentes).
- 299 payloads SQL preservados no bundle JSONL original.
- 383 versões únicas verificadas contra o ledger remoto.
- 0 versões em falta.
- 0 divergências de nome para a mesma versão.
- 0 versões adicionais no arquivo que não constem do ledger actual.

Os dois payloads adicionais foram obtidos em modo de leitura directamente de `supabase_migrations.schema_migrations`:
- `20261218223704_ot_032_expose_psychology_schema.sql`
- `20261218223740_ot_032_hr_document_templates.sql`

O bundle JSONL foi copiado sem alteração do branch de auditoria existente. Os dois ficheiros SQL foram guardados com o conteúdo `statements` devolvido pelo ledger remoto.

## Alerta de configuração PostgREST

A configuração actual de `authenticator` indica:

```
pgrst.db_schemas=public,graphql_public,storage,clinical,core,documents,fiscal,hospital,patient,pharmacy,psychology
```

A base de dados contém também os esquemas `accounting`, `api`, `audit`, `budget`, `diagnostics`, `finance`, `insurance` e `interop`, entre outros.

Existe uma proposta de migração na branch `integration/ot032-psychology-hr-workspaces-20261219` que acrescenta vários desses esquemas, mas o seu SQL para Psicologia não é igual ao payload remoto já aplicado em `20261218223704`. Não aplicar essa migração nem substituir a configuração actual sem rever grants, exposição de API, RLS e dependências dos módulos.

## Limites e bloqueios

- Este arquivo é uma cópia de segurança do histórico de migrações SQL, não um backup integral da base de dados.
- Não foi possível confirmar um backup Supabase recuperável com as ferramentas disponíveis.
- Não foi criado um novo branch de base de dados Supabase, porque a criação pode gerar custos de compute e exige cotação/confirmação.
- Nenhuma migração foi aplicada, revertida ou renumerada.
- Nenhuma tabela, política, função ou dado foi alterado.
- Nenhuma fusão foi feita em `main`.
- Nenhuma publicação Vercel foi executada.

## Próximos passos obrigatórios

1. Obter e validar um backup integral recuperável do Supabase.
2. Criar ambiente de homologação isolado, após confirmar o custo de compute.
3. Rever a configuração PostgREST e os privilégios de cada schema antes de qualquer alteração.
4. Comparar a definição SQL actual das funções, grants, RLS e templates RH com o código proposto.
5. Integrar alterações exclusivamente por Pull Request e após testes no ambiente isolado.

**Estado:** arquivo do ledger reconciliado (383/383); homologação e sincronização de produção continuam bloqueadas até existir backup integral recuperável e validação de segurança.
