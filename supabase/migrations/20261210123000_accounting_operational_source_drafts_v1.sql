-- Draft-only accounting integration for issued invoices, received payments and pharmacy dispensing.
-- Additive migration: no historical records are changed and no entries are posted automatically.

create unique index if not exists accounting_entries_org_source_unique
  on accounting.entries (organization_id, source_type, source_id)
  where source_id is not null;

create or replace function accounting.sync_operational_sources_internal(
  p_org uuid,
  p_start_date date,
  p_end_date date
) returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_ar uuid;
  v_revenue uuid;
  v_vat uuid;
  v_cash uuid;
  v_bank uuid;
  v_stock uuid;
  v_consumption uuid;
  v_sales_journal uuid;
  v_cash_journal uuid;
  v_bank_journal uuid;
  v_adjustment_journal uuid;
  v_period uuid;
  v_entry uuid;
  v_invoice record;
  v_payment record;
  v_dispense record;
  v_net numeric;
  v_tax numeric;
  v_total numeric;
  v_line integer;
  v_invoices integer := 0;
  v_payments integer := 0;
  v_dispenses integer := 0;
  v_duplicates integer := 0;
  v_no_period integer := 0;
  v_missing_mapping integer := 0;
  v_unlinked integer := 0;
  v_unsupported integer := 0;
begin
  if auth.uid() is null
     or not core.is_org_member(p_org)
     or not core.has_org_permission(p_org,'accounting.post') then
    raise exception 'ACCOUNTING_POST_REQUIRED' using errcode='42501';
  end if;
  if p_start_date is null or p_end_date is null or p_start_date>p_end_date
     or p_end_date-p_start_date>366 then
    raise exception 'INVALID_ACCOUNTING_SYNC_DATE_RANGE' using errcode='22023';
  end if;

  select id into v_ar from accounting.accounts where organization_id=p_org and account_code='31.1.2.1' and active and is_postable;
  select id into v_revenue from accounting.accounts where organization_id=p_org and account_code='62.1.1' and active and is_postable;
  select id into v_vat from accounting.accounts where organization_id=p_org and account_code='34.5.3.1' and active and is_postable;
  select id into v_cash from accounting.accounts where organization_id=p_org and account_code='45.1.1' and active and is_postable;
  select id into v_bank from accounting.accounts where organization_id=p_org and account_code='43.1.1' and active and is_postable;
  select id into v_stock from accounting.accounts where organization_id=p_org and account_code='26.1' and active and is_postable;
  select id into v_consumption from accounting.accounts where organization_id=p_org and account_code='71.1' and active and is_postable;
  select id into v_sales_journal from accounting.journals where organization_id=p_org and journal_code='VEN' and active;
  select id into v_cash_journal from accounting.journals where organization_id=p_org and journal_code='CX' and active;
  select id into v_bank_journal from accounting.journals where organization_id=p_org and journal_code='BNC' and active;
  select id into v_adjustment_journal from accounting.journals where organization_id=p_org and journal_code='AJU' and active;

  if not core.has_org_permission(p_org,'finance.read') then
    raise exception 'FINANCE_READ_REQUIRED' using errcode='42501';
  end if;

  for v_invoice in
    select i.id,i.issue_date,i.subtotal,i.discount_total,i.tax_total,i.total_amount
    from finance.invoices i
    where i.organization_id=p_org
      and i.invoice_type in ('invoice','invoice_receipt')
      and i.status in ('issued','partially_paid','paid')
      and i.issue_date between p_start_date and p_end_date
    order by i.issue_date,i.created_at,i.id
  loop
    if v_ar is null or v_revenue is null or (coalesce(v_invoice.tax_total,0)>0 and v_vat is null) or v_sales_journal is null then
      v_missing_mapping:=v_missing_mapping+1; continue;
    end if;
    select id into v_period from accounting.periods
      where organization_id=p_org and status='open'
        and v_invoice.issue_date between starts_on and ends_on
      order by starts_on desc limit 1;
    if v_period is null then v_no_period:=v_no_period+1; continue; end if;
    v_net:=round(coalesce(v_invoice.subtotal,0)-coalesce(v_invoice.discount_total,0),2);
    v_tax:=round(coalesce(v_invoice.tax_total,0),2);
    v_total:=round(coalesce(v_invoice.total_amount,0),2);
    if v_total<=0 or v_net<0 or v_tax<0 or round(v_net+v_tax,2)<>v_total then
      v_missing_mapping:=v_missing_mapping+1; continue;
    end if;
    v_entry:=null;
    insert into accounting.entries(organization_id,period_id,journal_id,entry_date,description,source_type,source_id,status,total_debit,total_credit,created_by)
    values(p_org,v_period,v_sales_journal,v_invoice.issue_date,'Integração automática — factura emitida','finance_invoice',v_invoice.id,'draft',v_total,v_total,auth.uid())
    on conflict (organization_id,source_type,source_id) where source_id is not null do nothing
    returning id into v_entry;
    if v_entry is null then v_duplicates:=v_duplicates+1; continue; end if;
    v_line:=1;
    insert into accounting.entry_lines(organization_id,entry_id,account_id,line_number,description,debit,credit)
    values(p_org,v_entry,v_ar,v_line,'Valor total da factura',v_total,0);
    v_line:=v_line+1;
    if v_net>0 then
      insert into accounting.entry_lines(organization_id,entry_id,account_id,line_number,description,debit,credit)
      values(p_org,v_entry,v_revenue,v_line,'Prestação de serviços hospitalares',0,v_net);
      v_line:=v_line+1;
    end if;
    if v_tax>0 then
      insert into accounting.entry_lines(organization_id,entry_id,account_id,line_number,description,debit,credit)
      values(p_org,v_entry,v_vat,v_line,'IVA liquidado conforme documento',0,v_tax);
    end if;
    v_invoices:=v_invoices+1;
  end loop;

  for v_payment in
    select p.id,p.invoice_id,p.payment_method,p.amount,p.received_at
    from finance.payments p
    where p.organization_id=p_org and p.invoice_id is not null
      and p.status='posted' and p.reversed_at is null
      and p.received_at::date between p_start_date and p_end_date
    order by p.received_at,p.created_at,p.id
  loop
    if not exists(select 1 from accounting.entries e where e.organization_id=p_org and e.source_type='finance_invoice' and e.source_id=v_payment.invoice_id) then
      v_unlinked:=v_unlinked+1; continue;
    end if;
    if v_payment.payment_method='cash' then
      if v_cash is null or v_cash_journal is null then v_missing_mapping:=v_missing_mapping+1; continue; end if;
      v_entry:=null;
      select id into v_period from accounting.periods where organization_id=p_org and status='open'
        and v_payment.received_at::date between starts_on and ends_on order by starts_on desc limit 1;
      if v_period is null then v_no_period:=v_no_period+1; continue; end if;
      insert into accounting.entries(organization_id,period_id,journal_id,entry_date,description,source_type,source_id,status,total_debit,total_credit,created_by)
      values(p_org,v_period,v_cash_journal,v_payment.received_at::date,'Integração automática — recebimento em numerário','finance_payment',v_payment.id,'draft',v_payment.amount,v_payment.amount,auth.uid())
      on conflict (organization_id,source_type,source_id) where source_id is not null do nothing returning id into v_entry;
      if v_entry is null then v_duplicates:=v_duplicates+1; continue; end if;
      insert into accounting.entry_lines(organization_id,entry_id,account_id,line_number,description,debit,credit)
      values(p_org,v_entry,v_cash,1,'Entrada em caixa',v_payment.amount,0),
            (p_org,v_entry,v_ar,2,'Regularização de conta de cliente',0,v_payment.amount);
      v_payments:=v_payments+1;
    elsif v_payment.payment_method='transfer' then
      if v_bank is null or v_bank_journal is null then v_missing_mapping:=v_missing_mapping+1; continue; end if;
      v_entry:=null;
      select id into v_period from accounting.periods where organization_id=p_org and status='open'
        and v_payment.received_at::date between starts_on and ends_on order by starts_on desc limit 1;
      if v_period is null then v_no_period:=v_no_period+1; continue; end if;
      insert into accounting.entries(organization_id,period_id,journal_id,entry_date,description,source_type,source_id,status,total_debit,total_credit,created_by)
      values(p_org,v_period,v_bank_journal,v_payment.received_at::date,'Integração automática — recebimento por transferência','finance_payment',v_payment.id,'draft',v_payment.amount,v_payment.amount,auth.uid())
      on conflict (organization_id,source_type,source_id) where source_id is not null do nothing returning id into v_entry;
      if v_entry is null then v_duplicates:=v_duplicates+1; continue; end if;
      insert into accounting.entry_lines(organization_id,entry_id,account_id,line_number,description,debit,credit)
      values(p_org,v_entry,v_bank,1,'Entrada em banco',v_payment.amount,0),
            (p_org,v_entry,v_ar,2,'Regularização de conta de cliente',0,v_payment.amount);
      v_payments:=v_payments+1;
    else
      v_unsupported:=v_unsupported+1;
    end if;
  end loop;

  if core.has_org_permission(p_org,'pharmacy.stock.read') then
    for v_dispense in
      select d.id,d.dispensed_at,round(sum(di.quantity*di.unit_cost_snapshot),2) total_cost
      from pharmacy.dispenses d
      join pharmacy.dispense_items di on di.organization_id=d.organization_id and di.dispense_id=d.id
      where d.organization_id=p_org and d.status='completed'
        and d.dispensed_at::date between p_start_date and p_end_date
      group by d.id,d.dispensed_at
      order by d.dispensed_at,d.id
    loop
      if v_stock is null or v_consumption is null or v_adjustment_journal is null then
        v_missing_mapping:=v_missing_mapping+1; continue;
      end if;
      select id into v_period from accounting.periods where organization_id=p_org and status='open'
        and v_dispense.dispensed_at::date between starts_on and ends_on order by starts_on desc limit 1;
      if v_period is null then v_no_period:=v_no_period+1; continue; end if;
      if v_dispense.total_cost<=0 then v_missing_mapping:=v_missing_mapping+1; continue; end if;
      v_entry:=null;
      insert into accounting.entries(organization_id,period_id,journal_id,entry_date,description,source_type,source_id,status,total_debit,total_credit,created_by)
      values(p_org,v_period,v_adjustment_journal,v_dispense.dispensed_at::date,'Integração automática — consumo de medicamentos dispensados','pharmacy_dispense',v_dispense.id,'draft',v_dispense.total_cost,v_dispense.total_cost,auth.uid())
      on conflict (organization_id,source_type,source_id) where source_id is not null do nothing returning id into v_entry;
      if v_entry is null then v_duplicates:=v_duplicates+1; continue; end if;
      insert into accounting.entry_lines(organization_id,entry_id,account_id,line_number,description,debit,credit)
      values(p_org,v_entry,v_consumption,1,'Custo dos medicamentos dispensados',v_dispense.total_cost,0),
            (p_org,v_entry,v_stock,2,'Saída de existências da Farmácia',0,v_dispense.total_cost);
      v_dispenses:=v_dispenses+1;
    end loop;
  end if;

  return jsonb_build_object(
    'created',jsonb_build_object('invoices',v_invoices,'payments',v_payments,'pharmacy_dispenses',v_dispenses),
    'skipped',jsonb_build_object('duplicates',v_duplicates,'no_open_period',v_no_period,'missing_account_or_journal_mapping',v_missing_mapping,'payment_without_accounted_invoice',v_unlinked,'unsupported_payment_method',v_unsupported),
    'status','draft_only',
    'posted_automatically',false
  );
end;
$function$;

create or replace function public.api_accounting_sync_operational_sources(
  p_organization_id uuid,
  p_start_date date,
  p_end_date date
) returns jsonb
language sql
security definer
set search_path to ''
as $function$
  select accounting.sync_operational_sources_internal(p_organization_id,p_start_date,p_end_date);
$function$;

revoke all on function accounting.sync_operational_sources_internal(uuid,date,date) from public, anon;
revoke all on function public.api_accounting_sync_operational_sources(uuid,date,date) from public, anon;
grant execute on function public.api_accounting_sync_operational_sources(uuid,date,date) to authenticated;
