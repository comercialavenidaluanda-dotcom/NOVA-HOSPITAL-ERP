# OT-020 — Fluxo operacional do Armazém Geral

## Estado desta entrega

Documento de desenho técnico e funcional para revisão. **Não cria tabelas, saldos, artigos, movimentos nem altera o Supabase.** A implementação deve ser feita em migração aditiva e interface própria, depois de validar o modelo com as estruturas actuais e executar testes numa branch/ambiente de homologação.

## 1. Limite de domínio

O Armazém Geral gere apenas materiais de consumo institucional não especializados.

| Tipo de artigo | Sistema responsável |
|---|---|
| Consumíveis comuns, limpeza, rouparia, expediente, informática consumível, peças e material de instalações | Armazém Geral |
| Medicamentos, soros e produtos farmacêuticos | Farmácia (`pharmacy.stock_locations / stock_lots / stock_movements`) |
| Reagentes, calibradores e consumíveis ligados a exames/equipamentos de diagnóstico | Inventário de Diagnóstico (`clinical.diagnostic_inventory_*`) |
| Equipamento médico duradouro, mobiliário, viaturas e activos | Património (`hospital.fixed_assets`) |
| Serviços sem stock físico | Aprovisionamento/Compras |

A classificação de destino é obrigatória na linha de compra. Não é permitido receber a mesma linha simultaneamente em dois domínios. Uma linha mal classificada fica em quarentena de recepção até correcção autorizada.

## 2. Circuito completo

1. **Catálogo institucional** — criar/actualizar artigo, SKU único por organização, código de barras opcional, categoria, unidade de medida, fabricante, controlo de lote/série/validade, níveis mínimo/máximo e destino.
2. **Armazéns** — criar armazém por organização e unidade, com código, nome, tipo (central, unidade, departamento, quarentena), responsável e localizações internas (zona/prateleira/estante). O departamento é opcional para armazéns centrais.
3. **Requisição interna** — departamento pede artigos e quantidades; valida disponibilidade e acessos; submete para aprovação. A requisição não altera o saldo.
4. **Aprovação e reserva** — aprovador autoriza total ou parcialmente; a reserva reduz a quantidade disponível, mas não o stock físico. A reserva expira/cancela apenas por acção auditada.
5. **Separação e entrega** — operador separa lote(s), confirma quantidades, regista saída e emite guia. O movimento de saída e a baixa do saldo são atómicos.
6. **Recepção de compras** — a recepção confirmada de uma encomenda encaminha cada linha segundo a classificação de destino. Para `general_stock`, exige armazém de destino e gera lote/entrada; para Farmácia, Diagnóstico ou Património chama o fluxo próprio já existente; para serviço, não gera stock.
7. **Transferência** — armazém de origem cria transferência; expedição retira do saldo disponível e coloca em trânsito; recepção no destino confirma quantidades, lote e condição e só então aumenta o saldo do destino. Permitir recepção parcial.
8. **Devolução** — devolução de departamento volta a uma localização de quarentena/inspecção; só após validação regressa a disponível.
9. **Inventário físico** — sessão de contagem por armazém/localização, com contagem cega opcional, reconferência e aprovação de diferenças. A contagem nunca altera directamente o saldo; a aprovação gera movimentos de ajuste compensatórios.
10. **Manutenção** — a ordem de trabalho pode reservar peças; consumo confirmado cria saída ligada à ordem, ao activo, ao técnico e ao centro de custo. Devolução de peças não utilizadas cria movimento de entrada.
11. **Alertas e relatórios** — abaixo do mínimo, ponto de reposição, artigos sem movimento, stock reservado/em trânsito/quarentena, lotes próximos da validade quando aplicável e histórico por artigo/armazém/departamento.
12. **Documentos** — requisição, autorização, guia de saída, transferência, recepção, contagem e ajuste usam o motor documental comum: guardar, pré-visualizar e emitir/descarregar PDF.

## 3. Modelo de dados proposto (a validar antes de migração)

Todas as tabelas devem conter `organization_id`, usar chaves compostas para garantir a coerência organização/unidade, índices de filtros de tenant e RLS com permissões específicas.

- `hospital.general_stock_categories`: categorias e subcategorias institucionais.
- `hospital.general_stock_items`: catálogo de artigos classificados exclusivamente como `general_stock`; SKU e barcode únicos por organização quando preenchidos.
- `hospital.general_stock_locations`: armazéns e localizações, ligados a unidade e opcionalmente departamento.
- `hospital.general_stock_lots`: lote, validade, série quando aplicável, localização, custo médio/valor de entrada e quantidades físicas/disponíveis/reservadas/em trânsito/quarentena.
- `hospital.general_stock_movements`: livro imutável de movimentos, com quantidade delta, tipo, lote, origem/destino, referência de origem, actor, data e motivo.
- `hospital.general_stock_requisitions` e `hospital.general_stock_requisition_items`: pedidos internos, aprovação, separação, entrega e confirmação de recepção.
- `hospital.general_stock_transfers` e `hospital.general_stock_transfer_items`: transferências, expedição e recepção parcial.
- `hospital.general_stock_counts` e `hospital.general_stock_count_items`: contagem física, reconferência, diferenças e aprovação.

Antes de criar qualquer tabela, verificar se algum objecto equivalente já existe na base real. Não reutilizar `pharmacy.stock_locations` como armazém geral: tem semântica e permissões farmacêuticas próprias.

## 4. Integração com Compras

A recepção actual usa `hospital.procurement_receipts`, `procurement_receipt_items` e `procurement_order_items`. O encaminhamento deve ser idempotente por linha de recepção:

- adicionar à linha de encomenda uma classificação de destino validada (ou tabela de encaminhamento equivalente);
- para stock geral, exigir `destination_location_id` e impedir confirmação se não houver localização válida;
- uma chave única por `receipt_item_id + destination_domain` impede duplicar a entrada ao repetir a operação;
- receber parcialmente só cria movimento da quantidade confirmada e aceite;
- itens danificados/rejeitados ficam fora do saldo disponível e seguem para quarentena/devolução;
- bens patrimoniais continuam a usar `api_register_received_procurement_asset`;
- medicamentos e artigos de diagnóstico não são inseridos no livro do Armazém Geral.

## 5. RPCs transaccionais propostas

Usar `SECURITY INVOKER` por defeito, `auth.uid()` obrigatório, verificação de `core.has_org_permission` e `core.has_facility_department_access` para todos os armazéns envolvidos. A função deve validar a organização e bloquear linhas/lotes com `FOR UPDATE` antes de calcular saldo.

- `api_general_stock_create_item`
- `api_general_stock_create_location`
- `api_general_stock_receive_procurement_receipt`
- `api_general_stock_create_requisition`
- `api_general_stock_review_requisition`
- `api_general_stock_fulfil_requisition`
- `api_general_stock_create_transfer`
- `api_general_stock_dispatch_transfer`
- `api_general_stock_receive_transfer`
- `api_general_stock_open_count`
- `api_general_stock_submit_count`
- `api_general_stock_approve_adjustment`
- `api_general_stock_consume_for_maintenance`
- `api_general_stock_return_material`

Os nomes são propostas, não funções actualmente disponíveis. Não conceder escrita directa nas tabelas de saldos ou no livro de movimentos ao cliente. Movimentos antigos não se editam nem apagam; corrigem-se por movimentos compensatórios autorizados.

## 6. Regras de saldo e concorrência

- Quantidade física = soma dos movimentos confirmados; disponível = físico menos reservas, quarentena e quantidades em trânsito conforme o estado.
- Não permitir saldo disponível negativo, incluindo em operações concorrentes.
- Recepção, saída, transferência e consumo de manutenção devem ser atómicos: actualização de saldo e movimento no mesmo commit.
- Transferência: origem baixa na expedição; destino sobe apenas na recepção. O trânsito é acompanhado na transferência, não duplicado como saldo disponível.
- Idempotência obrigatória para recepção de compra e chamadas repetidas de confirmação.
- Contagem aprovada gera apenas a diferença, com motivo, responsável e aprovador.
- Artigos com controlo de lote/validade exigem lote e validade; FEFO para artigos perecíveis quando aplicável.
- Unidades de medida e conversões devem ser explícitas; nunca converter caixa/unidade sem factor definido no artigo.

## 7. Permissões propostas

- `inventory.general.read`
- `inventory.general.catalog.manage`
- `inventory.general.location.manage`
- `inventory.general.requisition.create`
- `inventory.general.requisition.approve`
- `inventory.general.receipt.manage`
- `inventory.general.issue.manage`
- `inventory.general.transfer.manage`
- `inventory.general.count.manage`
- `inventory.general.adjust.approve`
- `inventory.general.maintenance.consume`

Os botões devem respeitar estas permissões na interface, mas a autorização efectiva é sempre validada na base de dados.

## 8. Testes de aceitação obrigatórios

- artigo duplicado por SKU/barcode é rejeitado dentro da mesma organização;
- utilizador de outra organização/unidade não consulta nem movimenta stock;
- recepção integral, parcial, danificada e repetida não duplica quantidades;
- tentativa de saída acima do saldo disponível falha sem deixar movimento parcial;
- duas saídas concorrentes não produzem saldo negativo;
- transferência entre unidades respeita acesso à origem e ao destino, com recepção parcial;
- contagem não muda saldo antes da aprovação; ajuste gera movimento compensatório;
- consumo e devolução de peças ficam ligados à ordem de manutenção;
- medicamentos, reagentes e activos são encaminhados para os respectivos módulos e não duplicados;
- PDFs são gerados através do motor documental comum;
- testar RLS, privilégios SQL, funções RPC, índices e advisors antes de homologar.

## 9. Sequência de implementação

A. Rever modelo e nomes de permissões com o estado real do Supabase.  
B. Criar migração aditiva em branch, sem aplicar em produção.  
C. Implementar RPCs transaccionais e políticas RLS.  
D. Implementar interface Armazéns/Stock Geral integrada no menu actual e Compras.  
E. Integrar consumo de peças com Manutenção e motor documental.  
F. Testar em preview com contas reais e papéis distintos.  
G. Rever diff, advisors e ledger; só depois decidir merge e aplicação no Supabase.

## 10. Estado conhecido na auditoria de 17-12-2026

- Existem tabelas de Compras e recepção em `hospital.procurement_*`, com RLS activo.
- Existem `pharmacy.stock_locations`, `stock_lots`, `stock_movements` e transferências próprias da Farmácia.
- Existe inventário especializado em `clinical.diagnostic_inventory_*`.
- Existe Património em `hospital.fixed_assets`.
- A consulta ao catálogo de tabelas não encontrou tabelas de armazém geral nem de movimentos gerais.
- As migrações OT-020 existentes cobrem o circuito de compras/recepção e registo patrimonial, mas não implementam o livro de stock geral descrito neste documento.

**Conclusão:** a OT-020 precisa de uma extensão própria para Armazém Geral. Este documento fecha o desenho do fluxo; a implementação continua pendente e não deve ser apresentada como funcional até a migração, RPCs, interface e homologação estarem concluídas.
