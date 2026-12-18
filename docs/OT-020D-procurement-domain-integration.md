# OT-020D — Integração operacional entre Compras e domínios de destino

## Estado
Draft de implementação. Esta especificação não declara integrações activas nem alterações aplicadas ao Supabase.

## Objectivo
Fechar o percurso da linha de compra até ao destino operacional correcto, com rastreabilidade ponta a ponta, sem duplicar stocks, activos ou lançamentos contabilísticos.

## Princípios obrigatórios
1. Auditoria do código, migrações e RPCs existentes antes de criar qualquer tabela, coluna, função ou permissão.
2. Reutilizar os contratos e motores institucionais existentes. Não criar um segundo motor de stock, património, documentos ou contabilidade.
3. Uma linha de compra tem um único domínio de destino e uma única recepção efectiva. Repetições devem ser idempotentes.
4. Não aceitar stock inicial, recepção, activo ou lançamento financeiro fictício para preencher demonstrações.
5. Não permitir escrita directa que contorne RPCs, RLS, FORCE RLS, validação de organização, unidade, departamento ou segregação de funções.
6. Não expor dados clínicos a Compras, Armazém Geral ou Contabilidade quando não forem necessários.
7. Todas as operações devem preservar referências à encomenda, linha, recepção, documento e movimento de origem.

## Domínios de encaminhamento
- `general_stock`: consumíveis e materiais gerais; a recepção cria movimentos no Armazém Geral OT-020.
- `pharmacy`: medicamentos e produtos farmacêuticos; encaminhar para o fluxo e inventário farmacêutico existentes. Nunca criar cópia em `general_stock`.
- `diagnostics`: reagentes, consumíveis e materiais de laboratório/imagiologia; encaminhar para o inventário próprio existente. Nunca criar cópia em stock geral.
- `asset`: equipamento e bens duradouros; criar ou actualizar o registo patrimonial através do fluxo existente, com número de inventário, série, localização, responsável, garantia e documento de aquisição quando esses campos/contratos já existirem.
- `service`: serviços e despesas sem stock nem activo; encaminhar para o circuito financeiro/contabilístico existente. Este é o valor canónico confirmado pela constraint `procurement_order_items_destination_domain_ck` da migração OT-020A; não usar `service_expense`.
- Destino não classificado: bloquear a recepção e exigir classificação explícita. Não inferir automaticamente o destino apenas pelo texto da descrição.

## Fluxo funcional
1. Compras cria e aprova a encomenda.
2. Cada linha é classificada para um domínio de destino, com artigo/referência de destino válida.
3. A recepção regista quantidades recebidas, rejeitadas e em falta, lote/série/validade quando aplicável, fornecedor, unidade e documento de suporte.
4. O servidor valida a encomenda, estado da linha, quantidade ainda recebível, destino, permissões e âmbito institucional.
5. Uma única transacção confirma a recepção e chama o mecanismo do domínio de destino já existente. Se o domínio não puder participar na mesma transacção, usar uma outbox durável e idempotente com estados explícitos; nunca marcar a recepção como concluída antes da confirmação do destino.
6. A reconciliação compara quantidades encomendadas, recebidas, rejeitadas, pendentes e aceites no destino.
7. A documentação institucional emite/arquiva a guia de recepção e mantém referências cruzadas aos movimentos ou activos gerados.
8. O custo é disponibilizado ao circuito contabilístico existente uma única vez, sem criar lançamento contabilístico paralelo.

## Regras de integridade e segurança
- Chave idempotente por linha de encomenda + evento de recepção; rejeitar repetição com conteúdo divergente.
- Bloqueio concorrente da linha da encomenda durante a recepção; não ultrapassar a quantidade aprovada menos a já recebida.
- Separação de funções: quem regista/recebe não aprova a própria recepção quando o modelo institucional exigir dupla validação.
- RLS e FORCE RLS nas novas tabelas, se forem estritamente necessárias; policies por organização e âmbito de unidade/departamento.
- RPCs com validação server-side de sessão, permissões e referências; não conceder permissões genéricas nem EXECUTE a anon.
- Não usar SECURITY DEFINER como atalho para resolver permissões. Se uma função privilegiada existente for indispensável, rever search_path, auth.uid(), grants e validação interna.
- Operações compensatórias e reversões auditáveis; nunca apagar movimentos confirmados.
- Segredos e service_role nunca entram no frontend.

## Entregáveis técnicos
- Mapa de contratos existentes por domínio: tabelas, RPCs, triggers, permissões, RLS e motor documental.
- Matriz de encaminhamento de artigos/categorias e validação de destino.
- Recepção parcial e total, rejeição, devolução ao fornecedor e reconciliação.
- Referências cruzadas entre Compras, destino, documento e Contabilidade.
- Interface operacional com estados reais, bloqueios e mensagens de erro accionáveis.
- Testes unitários/estáticos e testes SQL transaccionais; depois testes autenticados end-to-end com perfis distintos.
- Relatório de homologação com evidência e pendências.

## Critérios de aceitação
- Uma linha de compra para cada domínio cria exactamente um efeito no domínio correcto.
- Uma segunda submissão idêntica não duplica stock, activo, documento nem lançamento.
- Uma recepção acima da quantidade aprovada é recusada.
- Linhas sem destino ou destino incompatível são bloqueadas.
- Farmácia e Diagnóstico não apresentam cópias no Armazém Geral.
- Bens duradouros aparecem uma única vez no Património, com referência à compra.
- Contabilidade recebe referência/custo uma única vez e mantém o seu workflow de aprovação.
- Utilizadores de outra organização não conseguem consultar nem alterar operações.
- Perfis sem permissão não conseguem classificar, receber, aprovar ou reconciliar.
- Documentos podem ser pré-visualizados, emitidos, arquivados e reabertos pelo motor institucional existente.
- Testes de browser e Supabase concluídos antes de retirar o estado Draft.

## Dependências e bloqueios
- OT-020A/B/C (#65, #72, #73, #74) continuam em Draft e são dependências lógicas; não se assume que estejam aplicadas em produção.
- O projecto Supabase oficial foi inspeccionado em modo read-only. A execução de migrações, testes de escrita e homologação autenticada ainda não foram autorizados/executados.
- Não fazer merge, deploy ou aplicação em produção até validar a cadeia de dependências e a homologação real.

## Plano de trabalho
A. Inspeccionar migrações e código existentes de Compras, Farmácia, Diagnóstico, Património, Contabilidade e motor documental.
B. Documentar contratos reais e eliminar qualquer pressuposto não confirmado.
C. Implementar adaptadores apenas para os contratos confirmados, mantendo as transacções idempotentes.
D. Ligar a interface e documentos.
E. Testar isolamento, concorrência, repetição, reconciliação e permissões.
F. Manter Draft até aprovação técnica e validação Supabase/Vercel.


## Bloqueios comprovados na auditoria viva de 18-12-2026
- `public.api_receive_procurement_order` não recebe chave idempotente e `delivery_note_reference` não tem constraint UNIQUE; uma repetição parcial pode duplicar a recepção.
- A API de recepção farmacêutica opera sobre `pharmacy.purchase_orders` e `pharmacy.purchase_order_items`, separadas das tabelas centrais `hospital.procurement_*`; falta mapeamento e idempotência.
- A RPC de Diagnóstico `clinical.record_diagnostic_stock_movement` só movimenta lote existente e não recebe chave idempotente; falta criação transaccional do lote a partir da compra.
- O adaptador de Património `public.api_register_received_procurement_asset` existe para linhas com quantidade exactamente 1 e `asset_id` ainda vazio; exige teste autenticado.
- Não foi encontrada RPC contabilística de aquisição/recepção de compras; as RPCs existentes pesquisadas tratam regularização e reconciliação de pagamentos.
- O schema vivo ainda não contém as colunas de destino da OT-020A nem as tabelas `general_stock_*`.


## Hardening adicional da recepção central (18-12-2026)
- A auditoria confirmou zero linhas existentes em `hospital.procurement_receipts`; por isso a criação do índice único parcial por organização, encomenda e referência normalizada da guia não colide com dados actuais.
- A migração `20261218210000_ot020d_procurement_receipt_idempotency_scope.sql` torna a referência da guia/referência interna obrigatória, impede duas recepções com a mesma referência para a mesma encomenda e valida que uma repetição contém exactamente as mesmas linhas, quantidades, condições e notas.
- Repetição idêntica devolve a recepção existente com `status=already_processed`; reutilização da referência com payload diferente é recusada. A linha da encomenda é bloqueada durante a operação, protegendo a concorrência.
- A interface pede a referência antes de recalcular quantidades pendentes e consulta a recepção existente antes de iniciar; assim, um retry após perda de resposta não cria movimentos duplicados.
- A migração também aplica âmbito por unidade/departamento nas políticas RLS de recepções e itens, através de funções SECURITY DEFINER que apenas devolvem um booleano de acesso. A API de recepção valida o mesmo âmbito.
- Esta migração NÃO está aplicada ao Supabase oficial. Os testes de repetição, concorrência, isolamento por unidade e rollback continuam obrigatórios em ambiente isolado.


### Património — limitação do registo unitário
A função existente `api_register_received_procurement_asset` exige que a linha da encomenda tenha quantidade encomendada e recebida exactamente igual a 1. A interface foi corrigida para não oferecer registo patrimonial individual em linhas com múltiplas unidades; informa o utilizador de que deve separar os equipamentos em linhas unitárias. A extensão para registo em lote de vários activos exige uma operação transaccional própria e permanece pendente.


## Pré-condições de integração por domínio — verificação viva (18-12-2026)

A auditoria read-only encontrou zero registos nas seguintes tabelas: `hospital.procurement_orders`, `hospital.procurement_order_items`, `pharmacy.medications`, `pharmacy.stock_locations`, `pharmacy.stock_lots`, `clinical.diagnostic_inventory_items` e `clinical.diagnostic_inventory_lots`.

Isto significa que não existem ainda dados de catálogo/localização para testar os adaptadores. Não se deve criar stock automaticamente por correspondência textual de descrições.

### Contratos necessários antes da integração transaccional
- **Farmácia:** mapear cada linha de compra a um `pharmacy.medications.id` validado e a um `pharmacy.stock_locations.id` activo; exigir lote, validade, quantidade, custo, moeda e fornecedor. Criar lote + movimento de entrada na mesma transacção, com chave idempotente por recepção/linha.
- **Diagnóstico:** mapear a linha a `clinical.diagnostic_inventory_items.id`; exigir lote, validade, unidade, custo e localização de armazenamento; criar lote + movimento na mesma transacção, com chave idempotente.
- **Armazém Geral:** mapear para artigo e localização das tabelas OT-020A, ainda ausentes no schema oficial; não duplicar o stock da Farmácia ou do Diagnóstico.
- **Património:** manter registo unitário actual para linhas de quantidade 1; para quantidades superiores, implementar RPC transaccional de criação de vários activos, com código individual e ligação a cada unidade recebida.
- **Contabilidade:** definir primeiro o evento de aquisição, conta de inventário/despesa, fornecedor, IVA, diário e período. A função actual de sincronização operacional cria rascunhos para facturas, pagamentos e dispensa farmacêutica, mas não contabiliza recepções de compras.

### Bloqueio de homologação
Os adaptadores de destino não devem ser ligados até existirem catálogos e localizações validados, permissões por unidade, idempotência, testes de concorrência e reconciliação de rollback. O painel de reconciliação OT-020D não deve ser apresentado como integração concluída.
