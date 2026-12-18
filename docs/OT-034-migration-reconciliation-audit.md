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
