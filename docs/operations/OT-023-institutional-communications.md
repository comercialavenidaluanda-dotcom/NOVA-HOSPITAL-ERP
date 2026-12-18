# OT-023 — Notas de integração e migração

A interface, navegação e migração versionada foram adicionadas na branch de desenvolvimento. A migração `supabase/migrations/20261218120000_ot023_institutional_communications_v1.sql` foi criada e revista, mas NÃO foi aplicada ao Supabase oficial. Não foi feita qualquer alteração DDL na base de dados principal.

A migração inclui RLS/FORCE RLS, revogação explícita de privilégios anon/PUBLIC, validação de `communications.read`, `communications.send` e `communications.announce`, confirmação de leitura e directório restrito. A aplicação continua bloqueada até existir ambiente de teste isolado ou autorização para janela de manutenção controlada.

Antes de homologar:
1. Executar `supabase migration new ot023_institutional_communications_v1` no ambiente local do repositório.
2. Transferir o conteúdo de `OT-023-institutional-communications.sql` para o ficheiro de migração gerado.
3. Rever a migração e aplicá-la primeiro num ambiente de teste.
4. Adicionar o schema `communications` à lista de schemas expostos pela Supabase Data API, sem expor schemas adicionais desnecessários.
5. Executar os Security Advisors e testar permissões/RLS com pelo menos duas instituições e três perfis: membro, administrador e utilizador sem permissão.
6. Validar o directório: a RPC `communications.list_directory` só devolve ID e nome de membros activos, exige sessão e permissão de envio, e não expõe telefones nem emails.

A implementação não deve ser considerada operacional até estes passos estarem concluídos.
