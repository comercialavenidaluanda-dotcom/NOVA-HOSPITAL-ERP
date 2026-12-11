# NOVA HOSPITAL ERP — Auditoria técnica de prontidão para produção

**Data:** 2026-12-11  
**Supabase:** `kpeoczaqxucumgunfweq` (`kpeoczaqxucumgunfweq`)  
**GitHub:** `comercialavenidaluanda-dotcom/NOVA-HOSPITAL-ERP`  
**Branch de auditoria:** `audit/production-readiness-2026-12-11`

## Decisão

**NO-GO para produção clínica/fiscal.** A publicação Vercel está READY, mas isso só confirma que o deployment foi construído e publicado. Não prova a segurança operacional, os testes clínicos, a recuperação de backups nem a homologação fiscal.

## Estado confirmado nesta auditoria

- Supabase PostgreSQL 17, projecto activo.
- 316 migrações registadas como aplicadas.
- 58 ficheiros SQL em `supabase/migrations` na árvore actual de `main`.
- 54 registos têm correspondência por nome lógico com ficheiros no repositório.
- 262 registos não têm ficheiro correspondente por nome no conjunto actual. Esta contagem não prova perda de SQL nem divergência de esquema: é uma lacuna de rastreabilidade. Não reaplicar nem reconstruir migrações históricas por suposição.
- As migrações recentes de 10 e 11 de Dezembro estão registadas na base de dados, mas várias não têm ficheiros SQL correspondentes na branch `main`. Recuperar SQL original de commits, branches ou backups antes de qualquer consolidação.
- Security Advisor: 1 aviso de protecção contra palavras-passe comprometidas desactivada e 8 avisos de funções SECURITY DEFINER executáveis por authenticated.
- As oito funções públicas assinaladas foram inspeccionadas. Nenhuma permite execução a `anon`; as funções verificadas validam sessão e permissões no servidor ou encaminham para função interna que as valida. Não revogar EXECUTE nem alterar SECURITY DEFINER sem testes de regressão e substituição funcional.
- Cinco tabelas internas com RLS sem políticas explícitas já tinham sido identificadas em auditoria anterior; os privilégios directos de `anon` e `authenticated` foram verificados como ausentes. Manter o bloqueio por omissão e testar as RPCs que as usam.
- O repositório `main` não tem protecção de branch activa.
- O deployment Vercel de produção está READY e aponta para o commit mais recente da branch `main`.

## Correcções e decisões

1. **Migrações:** não executar novamente qualquer migração aplicada. Recuperar SQL original; comparar definições reais de tabelas, funções, triggers, grants e políticas antes de fechar cada lacuna.
2. **Funções privilegiadas:** manter as verificações actuais até testes de autorização negativos/positivos provarem uma alternativa equivalente. A detecção do linter é um sinal para revisão, não autorização para remover a função.
3. **Palavras-passe comprometidas:** activar a opção no Supabase Dashboard em Authentication → Settings → Password Security (Leaked Password Protection), depois repetir Security Advisor e testar criação/alteração de palavra-passe. Esta definição não é exposta pelas ferramentas de gestão de projecto disponíveis nesta execução.
4. **RLS e políticas sobrepostas:** preservar as políticas até mapear as permissões efectivas por organização, unidade, departamento e perfil. Não consolidar automaticamente.
5. **Branch principal:** activar protecção de `main` no GitHub, exigir pull request e verificações de CI antes de merge. A integração disponível nesta execução permite criar branch, mas não alterar as regras de protecção.
6. **Produção fiscal:** manter emissão fiscal real bloqueada até homologação AGT e configuração/certificação do produtor.
7. **Deploy:** não promover nem publicar alterações desta branch de auditoria em produção.

## Próximos passos

- Recuperar as migrações SQL em falta, começando pelas 52 entradas de 10–11 de Dezembro.
- Executar testes de autorização para as oito funções públicas SECURITY DEFINER, incluindo tentativa de acesso cruzado entre organizações.
- Activar leaked password protection no Dashboard e voltar a executar o Security Advisor.
- Configurar branch protection e CI em `main`.
- Preparar testes sintéticos ponta-a-ponta, backup/restauro e aceitação da unidade piloto.

**Regra:** todas as correcções devem ser incrementais, versionadas, reversíveis e testadas. Não apagar dados, não recriar tabelas, não reexecutar migrações e não activar emissão fiscal real nesta fase.
