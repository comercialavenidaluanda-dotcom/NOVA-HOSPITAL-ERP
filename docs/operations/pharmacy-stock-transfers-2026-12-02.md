# OT-004 — Transferências internas de stock da Farmácia

Data: 2026-12-02

## Implementação

Foram adicionadas as tabelas `pharmacy.stock_transfers` e `pharmacy.stock_transfer_items`, com RLS activo e FORCE RLS, e RPCs autenticadas:

- `api_pharmacy_list_transfers`
- `api_pharmacy_create_transfer`
- `api_pharmacy_dispatch_transfer`
- `api_pharmacy_receive_transfer_item`

Fluxo: rascunho → expedida/em trânsito → recepção parcial → recebida.

A criação do rascunho não movimenta stock. A expedição bloqueia e valida os lotes, reduz o saldo na origem e grava `transfer_out` na mesma transacção. A recepção aumenta o saldo no destino, preserva o lote, validade, fornecedor e custo, e grava `transfer_in`. Recepção parcial é suportada.

A autorização exige utilizador autenticado, permissão `pharmacy.stock.manage` e acesso aos locais de origem/destino. A leitura exige `pharmacy.read`. Não há permissões para `anon`.

A segunda migração de endurecimento impede colisões de número de lote com validade divergente e preserva estados `quarantined` e `recalled` no destino.

## Interface

A página Farmácia inclui:
- Formulário para criar transferência entre locais.
- Selecção dinâmica de lotes disponíveis e não expirados.
- Lista com origem, destino, número, artigo, lote, quantidade e estado.
- Acção de expedição para rascunhos.
- Recepção total ou parcial por artigo.

## Migrações aplicadas

- `20261202064043_ot004_pharmacy_stock_transfers_v1`
- `20261202064218_ot004_pharmacy_transfer_receipt_lot_safety_v1`

Os ficheiros SQL estão versionados em `supabase/migrations/` com os mesmos identificadores.

## Estado de validação

O deployment Vercel associado ao commit `9b2da1a9e5b492fb49e5c2061ae085367d8d7b11` ficou READY.

Na leitura da base de dados em 2026-12-02, o módulo Farmácia tinha zero medicamentos, fornecedores, locais de stock, lotes, movimentos, prescrições, encomendas e transferências. Por isso, o fluxo de transferência foi implementado e publicado, mas ainda não foi possível executar um teste operacional de ponta a ponta sem locais e lotes reais. Não foram criados dados fictícios nem alterados dados clínicos.

## Próximo passo de validação

Configurar, por utilizador autorizado, os locais reais (Farmácia Central, Urgência, Enfermarias e Bloco Operatório), registar catálogo e lotes reais e executar o ciclo de teste com duas contas autorizadas: expedição na origem e recepção no destino. Confirmar os movimentos e os saldos antes de homologar.
