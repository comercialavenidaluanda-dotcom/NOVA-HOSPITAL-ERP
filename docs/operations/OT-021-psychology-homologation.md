# OT-021 — Psicologia: matriz de homologação

## Estado
Implementação de interface e RPC transaccional preparada em branch de desenvolvimento. A migração `20261218180000_ot021_atomic_session_note_rpc.sql` NÃO foi aplicada ao Supabase oficial. O projecto oficial tem actualmente um registo profissional em estado `pending`; não existe profissional de Psicologia activo que permita executar o percurso clínico completo.

## Alterações desta entrega
- O loader inclui `id`, `user_id`, `status` e só carrega profissionais activos.
- Os tipos de sessão da interface correspondem ao CHECK real de `psychology.sessions`: `individual`, `family`, `group`, `parent_guidance`, `multidisciplinary`.
- A gravação de sessão e nota clínica passou para `psychology.create_session_with_note`, numa única transacção.
- A RPC valida autenticação, permissão `psychology.clinical.write`, acesso ao utente, profissional activo associado à conta e associação activa à clínica.
- O UUID de sessão funciona como chave idempotente: repetição com os mesmos dados devolve `already_processed`; reutilização com parâmetros diferentes é recusada.
- A nota é sempre criada com `author_professional_id` e `created_by` preenchidos pelo servidor.
- Campo de orientação familiar é guardado em `home_guidance`.

## Matriz obrigatória
| Cenário | Resultado esperado |
|---|---|
| Profissional activo, associado à instituição, clínica e utente autorizado | Sessão e nota criadas atomicamente |
| Profissional pendente/inactivo/suspenso | Negado |
| Utilizador sem `psychology.clinical.write` | Negado |
| Profissional activo sem associação à clínica | Negado |
| Utente fora do âmbito de acesso | Negado |
| Tipo de sessão fora do CHECK | Negado |
| Data final anterior à inicial | Negado |
| Repetição com o mesmo UUID e mesmos dados | `already_processed`, sem duplicação |
| Reutilização do UUID com dados diferentes | Negado |
| Falha ao inserir nota | Rollback da sessão e da nota |
| Profissional tenta consultar nota de outro autor sem supervisão/equipa autorizada | Negado por RLS |

## Critérios para fechar a OT
1. Aplicar a migração primeiro em ambiente de teste isolado.
2. Validar grants, SECURITY DEFINER, `search_path`, RLS e função com dois perfis e duas instituições.
3. Validar o registo profissional real, habilitação e associação à clínica; não activar contas fictícias.
4. Executar todos os cenários acima com utilizadores autenticados.
5. Testar agenda, avaliações, planos, consentimentos, histórico e documentos PDF.
6. Só depois aprovar a PR e integrar na publicação de produção.

## Limites actuais
- Sem profissional activo, o fluxo clínico não pode ser homologado.
- Sem ambiente de teste isolado, a migração não deve ser aplicada directamente à base de dados de produção.
- Preview Vercel READY não constitui teste clínico nem prova de conformidade.
