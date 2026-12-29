-- NOVA HOSPITAL ERP
-- OT-039: controlled payment channel intents for Multicaixa Express and bank transfer.
-- Cash continues through the existing finance.record_payment_internal flow.
-- Provider credentials and webhook processing must remain server-side.

BEGIN;

CREATE TABLE IF NOT EXISTS finance.payment_channel_transactions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL REFERENCES core.organizations(id) ON DELETE RESTRICT,
  invoice_id uuid NOT NULL,
  channel text NOT NULL,
  provider_code text NOT NULL,
  amount numeric(14,2) NOT NULL,
  currency_code text NOT NULL DEFAULT 'AOA',
  merchant_reference text NOT NULL,
  external_reference text,
  status text NOT NULL DEFAULT 'initiated',
  provider_status text,
  initiated_by uuid NOT NULL REFERENCES auth.users(id),
  confirmed_by uuid REFERENCES auth.users(id),
  confirmed_at timestamptz,
  expires_at timestamptz,
  failure_code text,
  failure_message text,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT payment_channel_transactions_invoice_scope_fk
    FOREIGN KEY (organization_id, invoice_id)
    REFERENCES finance.invoices (organization_id, id)
    ON DELETE RESTRICT,
  CONSTRAINT payment_channel_transactions_channel_check
    CHECK (channel IN ('multicaixa_express','bank_transfer')),
  CONSTRAINT payment_channel_transactions_amount_check
    CHECK (amount > 0),
  CONSTRAINT payment_channel_transactions_currency_check
    CHECK (currency_code ~ '^[A-Z]{3}$'),
  CONSTRAINT payment_channel_transactions_status_check
    CHECK (status IN ('initiated','pending','succeeded','failed','cancelled','expired')),
  CONSTRAINT payment_channel_transactions_reference_check
    CHECK (length(btrim(merchant_reference)) BETWEEN 4 AND 120),
  CONSTRAINT payment_channel_transactions_metadata_object_check
    CHECK (jsonb_typeof(metadata) = 'object'),
  CONSTRAINT payment_channel_transactions_org_id_unique
    UNIQUE (organization_id, id),
  CONSTRAINT payment_channel_transactions_merchant_reference_unique
    UNIQUE (organization_id, merchant_reference)
);

CREATE UNIQUE INDEX IF NOT EXISTS payment_channel_transactions_provider_reference_unique
  ON finance.payment_channel_transactions (organization_id, provider_code, external_reference)
  WHERE external_reference IS NOT NULL;

CREATE INDEX IF NOT EXISTS payment_channel_transactions_invoice_history_idx
  ON finance.payment_channel_transactions (organization_id, invoice_id, created_at DESC);

CREATE INDEX IF NOT EXISTS payment_channel_transactions_pending_idx
  ON finance.payment_channel_transactions (organization_id, channel, status, created_at)
  WHERE status IN ('initiated','pending');

ALTER TABLE finance.payment_channel_transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE finance.payment_channel_transactions FORCE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS payment_channel_transactions_read ON finance.payment_channel_transactions;
CREATE POLICY payment_channel_transactions_read
  ON finance.payment_channel_transactions
  FOR SELECT TO authenticated
  USING (
    core.has_org_permission(organization_id, 'finance.read')
    OR core.has_org_permission(organization_id, 'finance.cash.receive')
  );

DROP POLICY IF EXISTS payment_channel_transactions_insert ON finance.payment_channel_transactions;
CREATE POLICY payment_channel_transactions_insert
  ON finance.payment_channel_transactions
  FOR INSERT TO authenticated
  WITH CHECK (
    initiated_by = (SELECT auth.uid())
    AND core.has_org_permission(organization_id, 'finance.cash.receive')
    AND status IN ('initiated','pending')
    AND confirmed_by IS NULL
    AND confirmed_at IS NULL
    AND EXISTS (
      SELECT 1
      FROM finance.invoices i
      WHERE i.id = payment_channel_transactions.invoice_id
        AND i.organization_id = payment_channel_transactions.organization_id
        AND i.status IN ('issued','partially_paid')
        AND i.balance_due >= payment_channel_transactions.amount
    )
  );

REVOKE ALL ON finance.payment_channel_transactions FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT ON finance.payment_channel_transactions TO authenticated;

COMMENT ON TABLE finance.payment_channel_transactions IS
  'Pending and confirmed non-cash payment channel attempts. Provider callbacks and bank reconciliation must update this table server-side; never mark a payment paid from browser input.';
COMMENT ON COLUMN finance.payment_channel_transactions.metadata IS
  'Non-sensitive provider metadata only. Never store PAN, PIN, OTP, CVV, bank login credentials, or access tokens here.';

COMMIT;