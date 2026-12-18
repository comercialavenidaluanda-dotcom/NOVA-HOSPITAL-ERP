# OT-014 / OT-015 — Homologação de Manutenção e Helpdesk

## Estado desta entrega
- Interface operacional corrigida em `maintenance-helpdesk-module.js`.
- Migração aditiva preparada em `supabase/migrations/20261218150000_ot014_work_order_transition_guard_v1.sql`.
- A migração NÃO foi aplicada ao projecto Supabase oficial.
- Não foram alterados dados nem estruturas na base de dados durante esta etapa.
- A pré-visualização Vercel é apenas um build de branch; não equivale a homologação funcional.

## Protecções implementadas na interface
- Não apresentar UUIDs de utilizadores na lista de ordens.
- Só o técnico actualmente atribuído vê e pode submeter intervenções em ordens em execução/aguarda peças.
- Só o técnico atribuído pode iniciar/concluir a ordem através dos controlos da interface.
- A interface não oferece validação ao autor nem ao técnico executor.
- Notas internas são identificadas na cronologia do Helpdesk.
- Não aceitar novas mensagens num ticket fechado.
- Erros de carregamento das listas são apresentados com o nome da área e a mensagem devolvida.

## Protecção server-side preparada
A migração acrescenta um trigger de validação de transições sem alterar tabelas ou dados:
- impede alterações aos identificadores e à origem da ordem;
- exige permissão de atribuição para designar técnico;
- exige que o técnico atribuído inicie e conclua a ordem;
- exige resumo técnico e data de conclusão;
- exige validador autorizado diferente do autor e do executor;
- restringe transições de estado a caminhos previstos;
- mantém RLS/FORCE RLS existentes.

## Plano de testes antes de aplicar
1. Aplicar primeiro num projecto Supabase de teste isolado.
2. Testar perfis: solicitante, gestor de manutenção, técnico atribuído, técnico não atribuído e validador.
3. Testar transições: aprovado → atribuído → em execução → concluído → validado.
4. Confirmar que o executor não valida a própria ordem e que o autor também não a valida.
5. Testar rejeição de transições inválidas, alteração de organização/unidade/departamento e tentativa de atribuir a utilizador sem permissão.
6. Testar tickets: solicitante, agente Helpdesk, notas internas, incidentes de segurança, ticket fechado e reabertura.
7. Executar Security Advisor e confirmar eventos de auditoria sem duplicações.
8. Só depois de testes aprovados, agendar migração controlada para produção.

## Limitações conhecidas
- A separação executor/validador é agora protegida pela migração preparada, mas ainda não está activa na base de dados oficial.
- Não foram executados testes autenticados reais nesta sessão.
- A UI continua dependente das permissões RLS já configuradas e da associação correcta dos utilizadores à unidade/departamento.
