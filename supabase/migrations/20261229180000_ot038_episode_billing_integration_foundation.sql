-- NOVA HOSPITAL ERP
-- OT-038: episode-level billing linkage and multi-payer allocation foundation.
-- Additive migration: no existing financial, clinical, or document rows are deleted or rewritten.

BEGIN;

-- The episode/patient/tenant triple is the integrity anchor for every linked record.
ALTER TABLE hospital.inpatient_admissions
  ADD CONSTRAINT inpatient_admissions_id_org_patient_unique
  UNIQUE (id, organization_id, patient_id);

ALTER TABLE finance.invoices
  ADD COLUMN IF NOT EXISTS admission_id uuid;

ALTER TABLE finance.invoices
  ADD CONSTRAINT invoices_admission_patient_scope_fk
  FOREIGN KEY (admission_id, organization_id, patient_id)
  REFERENCES hospital.inpatient_admissions (id, organization_id, patient_id)
  NOT VALID;

ALTER TABLE finance.invoices
  ADD CONSTRAINT invoices_admission_requires_patient_check
  CHECK (admission_id IS NULL OR patient_id IS NOT NULL)
  NOT VALID;

CREATE INDEX IF NOT EXISTS invoices_episode_history_idx
  ON finance.invoices (organization_id, admission_id, issue_date DESC)
  WHERE admission_id IS NOT NULL;

-- Cash-receiving operators must be able to resolve the invoice in the payment
-- trigger; otherwise invoice RLS would hide it from users with cash.receive only.
DROP POLICY IF EXISTS finance_invoices_cash_receive_read ON finance.invoices;
CREATE POLICY finance_invoices_cash_receive_read
ON finance.invoices
FOR SELECT TO authenticated
USING (core.has_org_permission(organization_id, 'finance.cash.receive'));

-- Payments inherit the episode from the invoice, preventing cross-episode attribution.
ALTER TABLE finance.payments
  ADD COLUMN IF NOT EXISTS admission_id uuid;

ALTER TABLE finance.payments
  ADD CONSTRAINT payments_admission_patient_scope_fk
  FOREIGN KEY (admission_id, organization_id, patient_id)
  REFERENCES hospital.inpatient_admissions (id, organization_id, patient_id)
  NOT VALID;

CREATE OR REPLACE FUNCTION finance.sync_payment_episode_link()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_invoice finance.invoices%rowtype;
BEGIN
  IF NEW.invoice_id IS NULL THEN
    IF NEW.admission_id IS NOT NULL THEN
      RAISE EXCEPTION 'PAYMENT_EPISODE_REQUIRES_INVOICE';
    END IF;
    RETURN NEW;
  END IF;

  SELECT i.* INTO v_invoice
  FROM finance.invoices i
  WHERE i.id = NEW.invoice_id
    AND i.organization_id = NEW.organization_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'PAYMENT_INVOICE_NOT_FOUND_IN_ORGANIZATION';
  END IF;

  IF NEW.patient_id IS DISTINCT FROM v_invoice.patient_id THEN
    RAISE EXCEPTION 'PAYMENT_PATIENT_MUST_MATCH_INVOICE';
  END IF;

  IF NEW.admission_id IS NOT NULL
     AND NEW.admission_id IS DISTINCT FROM v_invoice.admission_id THEN
    RAISE EXCEPTION 'PAYMENT_EPISODE_MUST_MATCH_INVOICE';
  END IF;

  NEW.admission_id := v_invoice.admission_id;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS payments_sync_episode_link ON finance.payments;
CREATE TRIGGER payments_sync_episode_link
BEFORE INSERT OR UPDATE OF invoice_id, organization_id, patient_id, admission_id
ON finance.payments
FOR EACH ROW
EXECUTE FUNCTION finance.sync_payment_episode_link();

CREATE INDEX IF NOT EXISTS payments_episode_history_idx
  ON finance.payments (organization_id, admission_id, received_at DESC)
  WHERE admission_id IS NOT NULL;

-- Issued documents retain their own immutable content snapshot and gain a typed episode link.
ALTER TABLE documents.issued_documents
  ADD COLUMN IF NOT EXISTS admission_id uuid;

ALTER TABLE documents.issued_documents
  ADD CONSTRAINT issued_documents_admission_patient_scope_fk
  FOREIGN KEY (admission_id, organization_id, patient_id)
  REFERENCES hospital.inpatient_admissions (id, organization_id, patient_id)
  NOT VALID;

CREATE INDEX IF NOT EXISTS issued_documents_episode_history_idx
  ON documents.issued_documents (organization_id, admission_id, issued_at DESC)
  WHERE admission_id IS NOT NULL;

-- A single invoice may be split across patient, responsible person, company, insurer,
-- public programme, or another approved payer. Amounts represent allocated liability,
-- not cash received; actual payments remain in finance.payments.
CREATE TABLE IF NOT EXISTS finance.invoice_payer_allocations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL REFERENCES core.organizations(id),
  invoice_id uuid NOT NULL,
  payer_type text NOT NULL,
  payer_name text NOT NULL,
  payer_tax_id text,
  payer_reference text,
  allocated_amount numeric(14,2) NOT NULL,
  allocation_status text NOT NULL DEFAULT 'planned',
  notes text,
  created_by uuid NOT NULL REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT invoice_payer_allocations_invoice_scope_fk
    FOREIGN KEY (organization_id, invoice_id)
    REFERENCES finance.invoices (organization_id, id)
    ON DELETE RESTRICT,
  CONSTRAINT invoice_payer_allocations_type_check
    CHECK (payer_type IN ('patient','responsible_person','company','insurer','public_programme','other')),
  CONSTRAINT invoice_payer_allocations_amount_check
    CHECK (allocated_amount > 0),
  CONSTRAINT invoice_payer_allocations_status_check
    CHECK (allocation_status IN ('planned','confirmed','declined','cancelled')),
  CONSTRAINT invoice_payer_allocations_name_check
    CHECK (length(btrim(payer_name)) BETWEEN 2 AND 250),
  CONSTRAINT invoice_payer_allocations_org_id_unique
    UNIQUE (organization_id, id)
);

CREATE INDEX IF NOT EXISTS invoice_payer_allocations_invoice_idx
  ON finance.invoice_payer_allocations (organization_id, invoice_id, allocation_status);

ALTER TABLE finance.invoice_payer_allocations ENABLE ROW LEVEL SECURITY;
ALTER TABLE finance.invoice_payer_allocations FORCE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS invoice_payer_allocations_read ON finance.invoice_payer_allocations;
CREATE POLICY invoice_payer_allocations_read
ON finance.invoice_payer_allocations
FOR SELECT TO authenticated
USING (
  core.has_org_permission(organization_id, 'finance.read')
  OR core.has_org_permission(organization_id, 'finance.invoice.issue')
);

DROP POLICY IF EXISTS invoice_payer_allocations_insert ON finance.invoice_payer_allocations;
CREATE POLICY invoice_payer_allocations_insert
ON finance.invoice_payer_allocations
FOR INSERT TO authenticated
WITH CHECK (
  created_by = (SELECT auth.uid())
  AND core.has_org_permission(organization_id, 'finance.invoice.issue')
  AND EXISTS (
    SELECT 1 FROM finance.invoices i
    WHERE i.id = invoice_payer_allocations.invoice_id
      AND i.organization_id = invoice_payer_allocations.organization_id
      AND i.status IN ('draft','issued','partially_paid')
  )
);

DROP POLICY IF EXISTS invoice_payer_allocations_update ON finance.invoice_payer_allocations;
CREATE POLICY invoice_payer_allocations_update
ON finance.invoice_payer_allocations
FOR UPDATE TO authenticated
USING (
  core.has_org_permission(organization_id, 'finance.invoice.issue')
)
WITH CHECK (
  core.has_org_permission(organization_id, 'finance.invoice.issue')
  AND EXISTS (
    SELECT 1 FROM finance.invoices i
    WHERE i.id = invoice_payer_allocations.invoice_id
      AND i.organization_id = invoice_payer_allocations.organization_id
      AND i.status IN ('draft','issued','partially_paid')
  )
);

REVOKE ALL ON finance.invoice_payer_allocations FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON finance.invoice_payer_allocations TO authenticated;

-- Keep allocations within invoice value, including after an invoice total is amended.
CREATE OR REPLACE FUNCTION finance.guard_invoice_payer_allocation_total()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_invoice_total numeric(14,2);
  v_allocated numeric(14,2);
  v_invoice_id uuid;
  v_org_id uuid;
BEGIN
  IF TG_OP = 'DELETE' THEN
    v_invoice_id := OLD.invoice_id;
    v_org_id := OLD.organization_id;
  ELSE
    v_invoice_id := NEW.invoice_id;
    v_org_id := NEW.organization_id;
  END IF;

  SELECT i.total_amount INTO v_invoice_total
  FROM finance.invoices i
  WHERE i.id = v_invoice_id AND i.organization_id = v_org_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'PAYER_ALLOCATION_INVOICE_NOT_FOUND';
  END IF;

  SELECT COALESCE(sum(a.allocated_amount),0) INTO v_allocated
  FROM finance.invoice_payer_allocations a
  WHERE a.invoice_id = v_invoice_id
    AND a.organization_id = v_org_id
    AND a.allocation_status <> 'cancelled'
    AND (TG_OP <> 'UPDATE' OR a.id <> OLD.id);

  IF TG_OP <> 'DELETE' AND NEW.allocation_status <> 'cancelled' THEN
    v_allocated := v_allocated + NEW.allocated_amount;
  END IF;

  IF v_allocated > v_invoice_total THEN
    RAISE EXCEPTION 'PAYER_ALLOCATIONS_EXCEED_INVOICE_TOTAL';
  END IF;

  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS invoice_payer_allocation_total_guard ON finance.invoice_payer_allocations;
CREATE TRIGGER invoice_payer_allocation_total_guard
BEFORE INSERT OR UPDATE OR DELETE ON finance.invoice_payer_allocations
FOR EACH ROW
EXECUTE FUNCTION finance.guard_invoice_payer_allocation_total();

CREATE OR REPLACE FUNCTION finance.guard_invoice_total_against_payer_allocations()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_allocated numeric(14,2);
BEGIN
  IF NEW.total_amount IS NOT DISTINCT FROM OLD.total_amount THEN
    RETURN NEW;
  END IF;

  SELECT COALESCE(sum(a.allocated_amount),0) INTO v_allocated
  FROM finance.invoice_payer_allocations a
  WHERE a.invoice_id = NEW.id
    AND a.organization_id = NEW.organization_id
    AND a.allocation_status <> 'cancelled';

  IF v_allocated > NEW.total_amount THEN
    RAISE EXCEPTION 'INVOICE_TOTAL_BELOW_CONFIRMED_PAYER_ALLOCATIONS';
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS invoice_total_payer_allocation_guard ON finance.invoices;
CREATE TRIGGER invoice_total_payer_allocation_guard
BEFORE UPDATE OF total_amount ON finance.invoices
FOR EACH ROW
EXECUTE FUNCTION finance.guard_invoice_total_against_payer_allocations();

-- Validate only the new constraints; no pre-existing row is rewritten.
ALTER TABLE finance.invoices VALIDATE CONSTRAINT invoices_admission_patient_scope_fk;
ALTER TABLE finance.invoices VALIDATE CONSTRAINT invoices_admission_requires_patient_check;
ALTER TABLE finance.payments VALIDATE CONSTRAINT payments_admission_patient_scope_fk;
ALTER TABLE documents.issued_documents VALIDATE CONSTRAINT issued_documents_admission_patient_scope_fk;

COMMIT;
