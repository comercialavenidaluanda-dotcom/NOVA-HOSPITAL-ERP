# OT-008 — Homologação de segurança e controlos de acesso

## Estado da auditoria (18-12-2026)

- Supabase oficial: 217 tabelas em 13 esquemas funcionais; RLS activo em todas as 217.
- Security Advisor: análise completa, com alertas que ainda exigem tratamento.
- 12 funções SECURITY DEFINER em `public` acessíveis a `authenticated` foram revistas individualmente. São pontos de entrada intencionais; devem permanecer apenas quando validam autenticação, organização, permissão e âmbito, com `search_path` fixo.
- Quatro wrappers de contagem de inventário da Farmácia não verificavam a política de rotação obrigatória de palavra-passe antes de delegar para funções internas SECURITY DEFINER. Correcção aditiva preparada em `20261218190000_ot008_pharmacy_inventory_password_rotation_guard.sql`; ainda não aplicada.
- A protecção Supabase Auth contra palavras-passe comprometidas está desactivada. Requer activação na configuração Auth do projecto; não é configurável pela ligação de ferramentas disponível.
- Foram identificadas cinco políticas de Procurement com avaliação por linha de `auth.uid()`; a correcção de desempenho está preparada na PR #65, migração `20261218200000_ot020_procurement_rls_initplan_fix.sql`.
- O Advisor também reporta múltiplas políticas permissivas em várias tabelas, chaves estrangeiras sem índice e índices sem utilização. Estes alertas não devem ser resolvidos por remoção automática: cada política/índice tem de ser avaliado quanto à semântica, volume e plano de consulta.

## Matriz obrigatória de segurança

| Teste | Resultado esperado |
|---|---|
| Utilizador sem sessão invoca RPC SECURITY DEFINER | Negado |
| Utilizador com rotação de palavra-passe pendente invoca RPC operacional | Negado |
| Utilizador autenticado sem permissão invoca RPC | Negado |
| Utilizador de organização A consulta dados da organização B | Sem resultados/acesso negado |
| Utilizador sem acesso à unidade/departamento consulta recurso | Negado |
| Solicitante consulta ticket próprio | Permitido apenas dentro da organização e unidade autorizadas |
| Agente sem permissão de incidente de segurança consulta incidente | Negado |
| Utilizador sem permissão de auditoria consulta eventos | Negado |
| Tentativa de alterar/eliminar eventos de auditoria ou mensagens imutáveis | Negada |
| PDF institucional sem permissão documental | Negado |
| Conta sem MFA quando a política exigir MFA | Negado pela política de autenticação (a exigência institucional continua por configurar/testar) |

## Limites e dependências
- O módulo de Segurança apresenta o nível AAL e factores MFA existentes, mas não impõe por si só MFA obrigatório.
- A revogação/gestão de sessões noutros dispositivos não está homologada.
- A protecção contra palavras-passe comprometidas tem de ser activada na configuração Supabase Auth.
- As migrações de hardening continuam em Draft; não foram aplicadas à base oficial.
- A análise estrutural e o Security Advisor não substituem testes autenticados de duas organizações e perfis diferentes.

## Critério de fecho
A OT só pode ser considerada homologada depois de aplicar as migrações em ambiente isolado, executar todos os testes acima, repetir Security Advisor e comprovar que os alertas de segurança críticos foram resolvidos ou formalmente aceites.
