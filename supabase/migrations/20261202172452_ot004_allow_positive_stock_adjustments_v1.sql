-- OT-004: allow positive stock reconciliation adjustments.
-- quantity_received remains the original receipt quantity; the movement ledger
-- records later stock adjustments. Available stock can legitimately exceed the
-- original receipt quantity after a positive inventory correction.
ALTER TABLE pharmacy.stock_lots
  DROP CONSTRAINT stock_lots_check;

COMMENT ON COLUMN pharmacy.stock_lots.quantity_received IS
  'Quantidade registada na recepção original do lote. Ajustes posteriores são registados em pharmacy.stock_movements; o saldo disponível pode exceder esta quantidade após ajuste positivo.';
