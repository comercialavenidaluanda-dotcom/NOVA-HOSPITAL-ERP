# OT-020D — Auditoria estática dos contratos existentes

## Fonte e método
Inspecção estática do código e leitura read-only do schema/corpos das funções no projecto Supabase oficial, em 18-12-2026. Não foram aplicadas migrações, executadas escritas nem criados dados.

## Evidência confirmada no código

### Compras e Armazém Geral
O módulo OT-020 consulta:
- `procurement_orders`
- `procurement_order_items`
- `procurement_receipts`
- `procurement_receipt_items`

O ecrã de classificação apresenta os destinos `general_stock`, `pharmacy`, `diagnostics`, `asset` e `service`. A recepção OT-020 actualmente selecciona linhas recebidas em boas condições cujo destino é `general_stock` e ainda não tenham movimento de stock geral por `source_line_id`. O código não demonstra ainda um adaptador de recepção para os outros destinos.

### Farmácia
O frontend carrega o workspace através de `api_pharmacy_workspace` e consulta transferências através de `api_pharmacy_list_transfers`. O workspace devolve catálogos, fornecedores, locais, lotes, prescrições, linhas de prescrição e encomendas. Existe, portanto, um domínio farmacêutico separado, com inventário próprio; a integração não deve escrever no Armazém Geral nem criar uma segunda posição farmacêutica.

**Ainda por auditar:** RPCs de recepção de compra farmacêutica, ligações de encomendas/recepções ao inventário farmacêutico, idempotência, políticas RLS e permissões exactas.

### Diagnóstico
O código consulta no schema `clinical`:
- `diagnostic_inventory_items`
- `diagnostic_inventory_lots`
- `diagnostic_inventory_movements`
- `diagnostic_equipment`

A recepção de lote cria um lote com quantidade zero e depois chama `record_diagnostic_stock_movement` com tipo `receipt`. O frontend também contém operações directas de inserção para o catálogo de artigos, lotes e equipamentos. Não se deve reutilizar este fluxo a partir de Compras sem rever a função, triggers, constraints, permissões e atomicidade da operação de lote + movimento.

**Ainda por auditar:** relação das tabelas de Diagnóstico com `procurement_receipt_items`, políticas RLS, permissões, validação de lote/validade e comportamento de rollback se o movimento falhar depois da criação do lote.

### Património
O código de Diagnóstico contém `diagnostic_equipment` com `asset_code`, série, fabricante, modelo e localização. Este registo é de equipamento de Diagnóstico e não prova que seja o registo patrimonial institucional geral. Não converter automaticamente uma linha de compra em `diagnostic_equipment` nem criar um activo patrimonial sem confirmar o contrato do módulo Património (OT-019).

**Ainda por auditar:** tabelas patrimoniais, RPCs de aquisição/entrada, geração de número patrimonial, afectação, garantias, documentos e permissões.

### Contabilidade
O frontend carrega a área contabilística através de `api_accounting_workspace`. A existência deste workspace não demonstra, por si só, um fluxo de integração de facturas de fornecedor ou de recepções de compras. Não criar lançamentos contabilísticos directamente nem chamar funções de pagamentos/regularização como substituto do workflow de compras.

**Ainda por auditar:** modelo de fornecedores/facturas, contas a pagar, documentos de fornecedor, RPC de pré-validação e workflow de lançamento de aquisição, deduplicação por documento/recepção e permissões.

## Contrato de classificação de destino confirmado
A migração OT-020A define `procurement_order_items.destination_domain` com os valores `general_stock`, `pharmacy`, `diagnostics`, `asset` e `service`. A interface de classificação e a fila de reconciliação também usam `service`. A especificação funcional deve manter `service` como valor canónico; `service_expense` não é aceite pela constraint actual.

A recepção implementada em OT-020A é exclusivamente para `general_stock`. A existência de valores de destino para Farmácia, Diagnóstico, Património e Serviço não implica que os respectivos adaptadores de recepção já existam.

## Riscos identificados
1. A classificação de destino já existe na interface, mas o caminho de recepção confirmado no módulo OT-020 está limitado ao Armazém Geral.
2. O fluxo visível de Diagnóstico separa criação de lote e movimento; é necessário garantir atomicidade antes de integrar recepções externas.
3. O domínio Farmácia tem workspace e lotes próprios; copiar quantidades para o Armazém Geral causaria dupla contagem.
4. O equipamento de Diagnóstico não deve ser confundido com o cadastro patrimonial geral.
5. O workspace contabilístico não é prova de um endpoint seguro para lançar aquisições.
6. As PRs OT-020A/B/C continuam Draft; as suas migrações não podem ser presumidas como aplicadas no Supabase.

## Decisão técnica nesta fase
Não acrescentar ainda RPCs ou tabelas de integração. Primeiro obter os corpos e assinaturas das funções existentes, políticas RLS, grants, constraints e migrações de OT-019, Farmácia, Diagnóstico, Compras e Contabilidade. Depois implementar adaptadores transaccionais mínimos, um domínio de cada vez, com idempotência e testes de rollback.

## Bloqueio
O conector Supabase do projecto oficial devolveu erro de permissões. A inspecção do schema vivo e os testes SQL reais permanecem bloqueados. Nenhuma alteração foi aplicada na base de dados.


## Evidência adicional do Supabase oficial (read-only, 18-12-2026)

### Compras centrais
As tabelas `hospital.procurement_orders`, `hospital.procurement_order_items`, `hospital.procurement_receipts` e `hospital.procurement_receipt_items` existem. No schema vivo, `hospital.procurement_order_items` contém `asset_id`, mas ainda NÃO contém `destination_domain`, `general_stock_item_id`, `general_stock_location_id`, `pharmacy_medication_id` ou `diagnostic_item_id`. As sete tabelas `hospital.general_stock_*` propostas em OT-020A também não existem no projecto oficial. Logo, as migrações OT-020A/B/C continuam por aplicar.

### Recepção central
O corpo de `public.api_receive_procurement_order(uuid,uuid,text,text,jsonb)` foi inspeccionado. A função cria uma recepção confirmada e incrementa quantidades, mas não recebe chave de idempotência. A tabela `hospital.procurement_receipts` não tem unicidade sobre `delivery_note_reference`. Se uma recepção parcial for repetida após uma resposta perdida, o mesmo payload pode voltar a criar uma recepção e incrementar a linha enquanto ainda existir quantidade pendente. Este é um bloqueio de integridade: a integração não deve invocar esta RPC automaticamente até existir chave idempotente validada no servidor e teste de repetição/concor­rência.

### Farmácia
Existe `pharmacy.receive_purchase_order_item` (SECURITY DEFINER, search_path fixo), exposta por `public.api_pharmacy_receive_purchase_order_item`. O corpo opera sobre `pharmacy.purchase_orders` e `pharmacy.purchase_order_items`, não sobre `hospital.procurement_orders` / `hospital.procurement_order_items`. Não é, portanto, um adaptador directo para a compra central. Não recebe chave de idempotência; uma repetição pode criar novo lote e aumentar a quantidade recebida enquanto a encomenda farmacêutica ainda estiver parcialmente aberta. É necessário definir o mapeamento entre linhas de compra centrais e catálogo farmacêutico e acrescentar idempotência antes de ligar os dois fluxos.

### Diagnóstico
Existe `clinical.record_diagnostic_stock_movement` (SECURITY INVOKER). Exige um `diagnostic_inventory_lots` já existente, altera `quantity_available` e cria movimento; não cria o artigo/lote de recepção e não recebe chave de idempotência. A integração precisa de um adaptador transaccional que valide mapeamento de artigo, localização, lote, validade, fornecedor e quantidades, crie o lote e registe o movimento na mesma transacção, com idempotência.

### Património
Existe `public.api_register_received_procurement_asset`. A função liga-se directamente a `hospital.procurement_order_items`, exige recepção confirmada, quantidade encomendada e recebida exactamente igual a 1, `asset_id IS NULL`, e permissões `procurement.receipt.manage` + `maintenance.asset.manage`. Cria `hospital.fixed_assets`, regista evento patrimonial e actualiza `asset_id` na linha de compra. Este é o único adaptador de destino central observado nesta auditoria; continua a exigir teste autenticado e validação de unidade/departamento/segregação de funções.

### Contabilidade
O schema `accounting` tem contas, diários, lançamentos, mapeamentos operacionais e fluxos de regularização de pagamentos. A pesquisa de funções não encontrou RPC específica de recepção de compras/contas a pagar; as funções identificadas são de regularização de pagamentos e reconciliação. Não criar lançamentos directamente nem usar uma RPC de liquidação como substituto de contabilização de aquisição. É necessário definir o evento contabilístico de aquisição, documento fornecedor, contas de inventário/despesa/impostos/fornecedor e workflow de aprovação.

## Bloqueios actualizados
1. A migração de OT-020A/B/C não foi aplicada; o schema vivo ainda não tem as tabelas nem colunas de encaminhamento propostas.
2. A RPC central de recepção não é idempotente para repetições parciais.
3. O fluxo Farmácia usa encomendas próprias e não está ligado às encomendas centrais; também não é idempotente.
4. O fluxo Diagnóstico só movimenta lotes existentes e não implementa recepção central.
5. Património tem adaptador para unidades individuais (quantidade 1), mas falta testar o percurso e as excepções.
6. Não foi identificado adaptador de aquisição para Contabilidade.


## Hardening adicional da recepção central (18-12-2026)
- A auditoria confirmou zero linhas existentes em `hospital.procurement_receipts`; por isso a criação do índice único parcial por organização, encomenda e referência normalizada da guia não colide com dados actuais.
- A migração `20261218210000_ot020d_procurement_receipt_idempotency_scope.sql` torna a referência da guia/referência interna obrigatória, impede duas recepções com a mesma referência para a mesma encomenda e valida que uma repetição contém exactamente as mesmas linhas, quantidades, condições e notas.
- Repetição idêntica devolve a recepção existente com `status=already_processed`; reutilização da referência com payload diferente é recusada. A linha da encomenda é bloqueada durante a operação, protegendo a concorrência.
- A interface pede a referência antes de recalcular quantidades pendentes e consulta a recepção existente antes de iniciar; assim, um retry após perda de resposta não cria movimentos duplicados.
- A migração também aplica âmbito por unidade/departamento nas políticas RLS de recepções e itens, através de funções SECURITY DEFINER que apenas devolvem um booleano de acesso. A API de recepção valida o mesmo âmbito.
- Esta migração NÃO está aplicada ao Supabase oficial. Os testes de repetição, concorrência, isolamento por unidade e rollback continuam obrigatórios em ambiente isolado.
