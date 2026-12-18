CREATE OR REPLACE FUNCTION public.api_budget_execution_workspace(p_organization_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'budget', 'core', 'pg_temp'
AS $function$
declare
  v_result jsonb;
begin
  if auth.uid() is null then
    raise exception 'Autenticação obrigatória.' using errcode = '28000';
  end if;

  if not core.has_org_permission(p_organization_id, 'budget.read') then
    raise exception 'Sem permissão para consultar o orçamento.' using errcode = '42501';
  end if;

  select jsonb_build_object(
    'permissions', jsonb_build_object(
      'can_manage', core.has_org_permission(p_organization_id, 'accounting.manage'),
      'can_approve', (core.has_org_permission(p_organization_id, 'accounting.manage') AND core.has_org_permission(p_organization_id, 'budget.approve')),
      'can_pay', (core.has_org_permission(p_organization_id, 'accounting.manage') AND core.has_org_permission(p_organization_id, 'budget.pay'))
    ),
    'appropriations', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.fiscal_year desc, x.program_code asc, x.appropriation_code asc)
      from budget.v_appropriation_execution x
      where x.organization_id = p_organization_id
    ), '[]'::jsonb),
    'funding_sources', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.source_code asc)
      from budget.v_funding_receipts_summary x
      where x.organization_id = p_organization_id
    ), '[]'::jsonb),
    'programs', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.id, 'fiscal_year', p.fiscal_year, 'program_code', p.program_code,
        'program_name', p.program_name, 'functional_classification', p.functional_classification,
        'economic_classification', p.economic_classification, 'cost_center_code', p.cost_center_code,
        'facility_id', p.facility_id, 'status', p.status, 'created_at', p.created_at
      ) order by p.fiscal_year desc, p.program_code asc)
      from budget.programs p where p.organization_id = p_organization_id
    ), '[]'::jsonb),
    'commitments', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', c.id, 'appropriation_id', c.appropriation_id, 'commitment_number', c.commitment_number,
        'commitment_type', c.commitment_type, 'beneficiary_name', c.beneficiary_name, 'created_by', c.created_by,
        'procurement_reference', c.procurement_reference, 'description', c.description,
        'amount', c.amount, 'commitment_date', c.commitment_date, 'status', c.status,
        'approved_at', c.approved_at, 'created_at', c.created_at
      ) order by c.commitment_date desc, c.created_at desc)
      from (
        select * from budget.commitments
        where organization_id = p_organization_id
        order by commitment_date desc, created_at desc limit 100
      ) c
    ), '[]'::jsonb),
    'expenditures', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', e.id, 'commitment_id', e.commitment_id, 'expenditure_number', e.expenditure_number,
        'expenditure_type', e.expenditure_type, 'document_reference', e.document_reference,
        'supplier_invoice_reference', e.supplier_invoice_reference, 'description', e.description,
        'gross_amount', e.gross_amount, 'expenditure_date', e.expenditure_date, 'status', e.status,
        'verified_at', e.verified_at, 'liquidated_at', e.liquidated_at, 'created_at', e.created_at
      ) order by e.expenditure_date desc, e.created_at desc)
      from (
        select * from budget.expenditures
        where organization_id = p_organization_id
        order by expenditure_date desc, created_at desc limit 100
      ) e
    ), '[]'::jsonb),
    'payment_orders', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', po.id, 'expenditure_id', po.expenditure_id, 'payment_order_number', po.payment_order_number,
        'amount', po.amount, 'payment_method', po.payment_method, 'beneficiary_name', po.beneficiary_name,
        'bank_name', po.bank_name, 'due_date', po.due_date, 'status', po.status,
        'payment_reference', po.payment_reference, 'paid_at', po.paid_at, 'created_by', po.created_by, 'authorized_by', po.authorized_by, 'paid_by', po.paid_by,
        'authorized_at', po.authorized_at, 'created_at', po.created_at
      ) order by po.created_at desc)
      from (
        select * from budget.payment_orders
        where organization_id = p_organization_id
        order by created_at desc limit 100
      ) po
    ), '[]'::jsonb),
    'bank_reconciliation_lines', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', br.id, 'bank_account_label', br.bank_account_label, 'statement_reference', br.statement_reference,
        'transaction_date', br.transaction_date, 'description', br.description,
        'debit_amount', br.debit_amount, 'credit_amount', br.credit_amount,
        'bank_transaction_reference', br.bank_transaction_reference, 'matched_payment_order_id', br.matched_payment_order_id,
        'reconciliation_status', br.reconciliation_status, 'matched_at', br.matched_at, 'notes', br.notes
      ) order by br.transaction_date desc, br.imported_at desc)
      from (select * from accounting.bank_reconciliation_lines where organization_id=p_organization_id order by transaction_date desc, imported_at desc limit 200) br
    ), '[]'::jsonb),
    'adjustments', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', a.id, 'appropriation_id', a.appropriation_id, 'adjustment_number', a.adjustment_number,
        'adjustment_type', a.adjustment_type, 'amount', a.amount, 'justification', a.justification,
        'legal_reference', a.legal_reference, 'status', a.status,
        'requested_at', a.requested_at, 'decided_at', a.decided_at, 'decision_note', a.decision_note
      ) order by a.requested_at desc)
      from (
        select * from budget.appropriation_adjustments
        where organization_id = p_organization_id
        order by requested_at desc limit 100
      ) a
    ), '[]'::jsonb),
    'funding_receipts', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', fr.id, 'funding_source_id', fr.funding_source_id, 'receipt_number', fr.receipt_number,
        'receipt_date', fr.receipt_date, 'amount', fr.amount, 'currency_code', fr.currency_code,
        'treasury_reference', fr.treasury_reference, 'description', fr.description,
        'status', fr.status, 'confirmed_at', fr.confirmed_at, 'created_at', fr.created_at
      ) order by fr.receipt_date desc, fr.created_at desc)
      from (
        select * from budget.funding_receipts
        where organization_id = p_organization_id
        order by receipt_date desc, created_at desc limit 100
      ) fr
    ), '[]'::jsonb),
    'workflow_events', coalesce((
      select jsonb_agg(to_jsonb(w) order by w.occurred_at desc)
      from (
        select resource_type, resource_id, event_action, from_status, to_status,
               actor_user_id, reason, metadata, occurred_at
        from budget.workflow_events
        where organization_id = p_organization_id
        order by occurred_at desc limit 100
      ) w
    ), '[]'::jsonb),
    'totals', (
      select jsonb_build_object(
        'programs', (select count(*) from budget.programs where organization_id = p_organization_id),
        'appropriations', count(*),
        'initial_amount', coalesce(sum(initial_amount), 0),
        'revised_amount', coalesce(sum(initial_amount + revised_amount), 0),
        'reserved_amount', coalesce(sum(reserved_amount), 0),
        'committed_amount', coalesce(sum(committed_amount), 0),
        'liquidated_amount', coalesce(sum(liquidated_amount), 0),
        'paid_amount', coalesce(sum(paid_amount), 0),
        'available_to_reserve', coalesce(sum(greatest(initial_amount + revised_amount - reserved_amount, 0)), 0),
        'uncommitted_amount', coalesce(sum(greatest(initial_amount + revised_amount - committed_amount, 0)), 0),
        'commitments_count', (select count(*) from budget.commitments where organization_id = p_organization_id),
        'expenditures_count', (select count(*) from budget.expenditures where organization_id = p_organization_id),
        'payment_orders_count', (select count(*) from budget.payment_orders where organization_id = p_organization_id),
        'pending_adjustments_count', (select count(*) from budget.appropriation_adjustments where organization_id = p_organization_id and status = 'submitted'),
        'confirmed_receipts_amount', (select coalesce(sum(amount), 0) from budget.funding_receipts where organization_id = p_organization_id and status = 'confirmed')
      )
      from budget.appropriations
      where organization_id = p_organization_id
    )
  ) into v_result;

  return v_result;
end;
$function$
