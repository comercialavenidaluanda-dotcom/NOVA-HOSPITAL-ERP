# OT-020D — Monitor de reconciliação de recepções externas

## Entrega de interface
Foi acrescentado ao módulo Armazém Geral um painel de reconciliação de recepções confirmadas cujo destino de compra é:
- Farmácia (`pharmacy`)
- Diagnóstico (`diagnostics`)
- Património (`asset`)
- Serviço (`service`)

O painel apresenta contagens por destino e uma grelha com referência da recepção, encomenda, artigo, condição, quantidade e estado de acompanhamento.

## Semântica dos estados
- Linha em boas condições: `Pendente de confirmação no módulo de destino`.
- Linha não conforme ou sem condição boa: `Bloqueado — não conforme / requer análise`.

O painel é deliberadamente de acompanhamento e não declara que o artigo já foi integrado no destino. Não cria lote farmacêutico, lote de Diagnóstico, activo patrimonial, custo ou lançamento contabilístico.

## Regras de consulta
- Usa as linhas de recepção e encomenda já carregadas pelo módulo.
- A consulta de encomendas passou a incluir também encomendas concluídas (até 1.000 registos) para preservar a referência da encomenda na reconciliação; a lista de classificação continua limitada a encomendas emitidas/parcialmente recebidas.
- Não introduz novas tabelas, colunas, RPCs ou permissões.
- Mantém o isolamento institucional já aplicado nas consultas através de `organization_id`.

## Validação realizada
- O ficheiro `general-warehouse-module.js` foi compilado com `new Function(...)` após a alteração: sintaxe JavaScript válida.
- A alteração foi verificada no branch OT-020D.
- Não foi possível validar o comportamento em browser nem executar consultas reais, porque o conector Supabase do projecto oficial continua sem permissões nesta sessão.

## Limitação conhecida
A reconciliação cruzada ainda não consegue provar que a recepção foi efectivamente lançada na Farmácia, Diagnóstico ou Património. Para isso, a próxima fase exige confirmar no schema vivo:
1. As funções `api_pharmacy_receive_purchase_order_item` e `api_pharmacy_receive_stock`, e os seus vínculos às linhas de Compras.
2. A função `record_diagnostic_stock_movement`, constraints e atomicidade da criação de lote + movimento.
3. O cadastro patrimonial institucional e o respectivo fluxo de aquisição.
4. O workflow de facturas/contas a pagar e lançamento de aquisição na Contabilidade.

Não implementar adaptadores de escrita até confirmar estes contratos, grants, RLS/FORCE RLS, transacções e idempotência.
