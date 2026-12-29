-- OT-039 follow-up: explicit, audited bank-transfer confirmation by an authorized finance operator.
BEGIN;

CREATE OR REPLACE FUNCTION finance.confirm_bank_transfer_internal(
  p_organization_id uuid,
  p_transaction_id uuid,
  p_bank_reference text
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_tx finance.payment_channel_transactions%rowtype;
  v_invoice finance.invoices%rowtype;
  v_payment finance.payments%rowtype;
  v_idempotency text;
BEGIN
  IF auth.uid() IS NULL
     OR NOT core.is_org_member(p_organization_id)
     OR NOT core.has_org_permission(p_organization_id, 'finance.cash.receive') THEN
    RAISE EXCEPTION 'BANK_TRANSFER_CONFIRM_PERMISSION_REQUIRED' USING ERRCODE='42501';
  END IF;

  IF nullif(trim(coalesce(p_bank_reference,'')), '') IS NULL
     OR length(trim(p_bank_reference)) > 120 THEN
    RAISE EXCEPTION 'VALID_BANK_REFERENCE_REQUIRED';
  END IF;

  SELECT * INTO v_tx
  FROM finance.payment_channel_transactions
  WHERE id=p_transaction_id AND organization_id=p_organization_id
  FOR UPDATE;

  IF NOT FOUND OR v_tx.channel <> 'bank_transfer' THEN
    RAISE EXCEPTION 'BANK_TRANSFER_TRANSACTION_NOT_FOUND';
  END IF;

  v_idempotency := 'channel:' || v_tx.id::text;

  SELECT * INTO v_payment
  FROM finance.payments
  WHERE organization_id=p_organization_id AND idempotency_key=v_idempotency;

  IF FOUND THEN
    RETURN jsonb_build_object('duplicate',true,'payment',to_jsonb(v_payment),'transaction_id',v_tx.id);
  END IF;

  IF v_tx.status <> 'pending' THEN
    RAISE EXCEPTION 'BANK_TRANSFER_NOT_PENDING';
  END IF;

  SELECT * INTO v_invoice
  FROM finance.invoices
  WHERE id=v_tx.invoice_id AND organization_id=p_organization_id
  FOR UPDATE;

  IF NOT FOUND OR v_invoice.status NOT IN ('issued','partially_paid')
     OR v_tx.amount > v_invoice.balance_due THEN
    RAISE EXCEPTION 'INVOICE_BALANCE_UNAVAILABLE';
  END IF;

  INSERT INTO finance.payments(
    organization_id, invoice_id, patient_id, cash_session_id,
    payment_method, amount, currency_code, payment_reference,
    status, received_by, received_at, notes, idempotency_key
  ) VALUES (
    p_organization_id, v_invoice.id, v_invoice.patient_id, NULL,
    'transfer', v_tx.amount, v_tx.currency_code,
    trim(p_bank_reference), 'posted', auth.uid(), now(),
    'Transferência bancária confirmada manualmente. Referência interna: ' || v_tx.merchant_reference,
    v_idempotency
  ) RETURNING * INTO v_payment;

  UPDATE finance.invoices
  SET amount_paid=amount_paid+v_tx.amount,
      balance_due=balance_due-v_tx.amount,
      status=CASE WHEN balance_due-v_tx.amount=0 THEN 'paid' ELSE 'partially_paid' END,
      updated_at=now()
  WHERE id=v_invoice.id AND organization_id=p_organization_id;

  UPDATE finance.payment_channel_transactions
  SET status='succeeded',
      provider_status='manually_reconciled',
      confirmed_by=auth.uid(),
      confirmed_at=now(),
      external_reference=coalesce(external_reference,trim(p_bank_reference)),
      metadata=metadata || jsonb_build_object('bank_confirmation_reference',trim(p_bank_reference)),
      updated_at=now()
  WHERE id=v_tx.id AND organization_id=p_organization_id;

  RETURN jsonb_build_object(
    'duplicate',false,
    'transaction_id',v_tx.id,
    'payment',to_jsonb(v_payment),
    'invoice_balance_due',v_invoice.balance_due-v_tx.amount,
    'receipt_required',true
  );
END;
$function$;

REVOKE ALL ON FUNCTION finance.confirm_bank_transfer_internal(uuid,uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION finance.confirm_bank_transfer_internal(uuid,uuid,text) TO authenticated;

COMMENT ON FUNCTION finance.confirm_bank_transfer_internal(uuid,uuid,text) IS
  'Confirms a pending bank transfer only after an authorized finance operator reconciles it against the bank statement. Idempotent by payment channel transaction.';

COMMIT;