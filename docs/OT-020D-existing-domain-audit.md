# OT-020D — Auditoria estática dos contratos existentes

## Fonte e método
Inspecção estática do `index.html` e de `general-warehouse-module.js` na branch `feat/ot020c-warehouse-documents`, em 17-12-2026. Esta auditoria não substitui a leitura do schema vivo, das migrações completas, das políticas RLS nem dos corpos das funções no Supabase.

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
