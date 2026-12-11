-- NOVA HOSPITAL ERP | Match settled provider batches to imported bank credits
alter table accounting.bank_reconciliation_lines add column if not exists matched_settlement_batch_id uuid;
do $$ begin
 if not exists(select 1 from pg_constraint where conname='bank_recon_settlement_batch_fk') then
  alter table accounting.bank_reconciliation_lines add constraint bank_recon_settlement_batch_fk
   foreign key(organization_id,matched_settlement_batch_id) references accounting.payment_settlement_batches(organization_id,id);
 end if;
end $$;
create unique index if not exists bank_recon_one_line_per_settlement on accounting.bank_reconciliation_lines(organization_id,matched_settlement_batch_id) where matched_settlement_batch_id is not null;
create or replace function accounting.match_bank_settlement_batch_internal(p_organization_id uuid,p_statement_line_id uuid,p_batch_id uuid)
returns jsonb language plpgsql security invoker set search_path=''
as $function$
declare v_line accounting.bank_reconciliation_lines%rowtype; v_batch accounting.payment_settlement_batches%rowtype;
begin
 if auth.uid() is null or not core.is_org_member(p_organization_id) or not core.has_org_permission(p_organization_id,'accounting.manage') then raise exception 'ACCOUNTING_MANAGE_REQUIRED' using errcode='42501'; end if;
 select * into v_line from accounting.bank_reconciliation_lines where organization_id=p_organization_id and id=p_statement_line_id for update;
 if not found then raise exception 'BANK_STATEMENT_LINE_NOT_FOUND'; end if;
 select * into v_batch from accounting.payment_settlement_batches where organization_id=p_organization_id and id=p_batch_id for update;
 if not found then raise exception 'SETTLEMENT_BATCH_NOT_FOUND'; end if;
 if v_line.reconciliation_status<>'unmatched' or v_line.credit_amount<=0 or v_line.debit_amount<>0 or v_line.matched_payment_order_id is not null or v_line.matched_settlement_batch_id is not null then raise exception 'BANK_LINE_NOT_ELIGIBLE_FOR_SETTLEMENT_MATCH'; end if;
 if v_batch.status<>'settled' then raise exception 'SETTLEMENT_BATCH_NOT_SETTLED'; end if;
 if v_batch.net_amount<>v_line.credit_amount then raise exception 'SETTLEMENT_AMOUNT_MISMATCH'; end if;
 if nullif(btrim(v_batch.bank_reference),'') is null or v_batch.bank_reference<>v_line.bank_transaction_reference then raise exception 'SETTLEMENT_BANK_REFERENCE_MISMATCH'; end if;
 if v_line.transaction_date<v_batch.settlement_date then raise exception 'BANK_CREDIT_PRECEDES_SETTLEMENT_DATE'; end if;
 update accounting.bank_reconciliation_lines set reconciliation_status='matched',matched_settlement_batch_id=v_batch.id,matched_by=auth.uid(),matched_at=now() where organization_id=p_organization_id and id=p_statement_line_id;
 return jsonb_build_object('statement_line_id',p_statement_line_id,'settlement_batch_id',p_batch_id,'matched_amount',v_line.credit_amount,'status','matched','accounting_commission_entry_created',false);
end; $function$;
revoke all on function accounting.match_bank_settlement_batch_internal(uuid,uuid,uuid) from public;
grant execute on function accounting.match_bank_settlement_batch_internal(uuid,uuid,uuid) to authenticated;
create or replace function accounting.payment_settlement_reconciliation_workspace_internal(p_organization_id uuid,p_start_date date,p_end_date date)
returns jsonb language plpgsql security invoker set search_path=''
as $function$
declare v_data jsonb; v_summary jsonb;
begin
 if auth.uid() is null or not core.is_org_member(p_organization_id) or not (core.has_org_permission(p_organization_id,'accounting.read') or core.has_org_permission(p_organization_id,'accounting.manage')) then raise exception 'ACCOUNTING_READ_REQUIRED' using errcode='42501'; end if;
 if p_start_date is null or p_end_date is null or p_start_date>p_end_date or p_end_date-p_start_date>366 then raise exception 'INVALID_SETTLEMENT_DATE_RANGE' using errcode='22023'; end if;
 select coalesce(jsonb_agg(jsonb_build_object('batch_id',b.id,'provider',b.provider_name,'channel',b.channel,'provider_reference',b.provider_reference,'bank_reference',b.bank_reference,'settlement_date',b.settlement_date,'gross_amount',b.gross_amount,'commission_amount',b.commission_amount,'other_deductions',b.other_deductions,'net_amount',b.net_amount,'batch_status',b.status,'bank_match_status',case when l.id is null then 'pending' else l.reconciliation_status end,'bank_transaction_reference',l.bank_transaction_reference,'bank_credit',l.credit_amount) order by b.settlement_date desc),'[]'::jsonb) into v_data
 from accounting.payment_settlement_batches b left join accounting.bank_reconciliation_lines l on l.organization_id=b.organization_id and l.matched_settlement_batch_id=b.id
 where b.organization_id=p_organization_id and b.settlement_date between p_start_date and p_end_date;
 select jsonb_build_object('batch_count',count(*)::integer,'net_settled',coalesce(sum(net_amount) filter(where status='settled'),0),'matched_count',count(*) filter(where id in(select matched_settlement_batch_id from accounting.bank_reconciliation_lines where organization_id=p_organization_id and matched_settlement_batch_id is not null)),'pending_bank_match_count',count(*) filter(where status='settled' and id not in(select matched_settlement_batch_id from accounting.bank_reconciliation_lines where organization_id=p_organization_id and matched_settlement_batch_id is not null))) into v_summary
 from accounting.payment_settlement_batches where organization_id=p_organization_id and settlement_date between p_start_date and p_end_date;
 return jsonb_build_object('summary',v_summary,'settlements',v_data,'read_only',true);
end; $function$;
revoke all on function accounting.payment_settlement_reconciliation_workspace_internal(uuid,date,date) from public;
grant execute on function accounting.payment_settlement_reconciliation_workspace_internal(uuid,date,date) to authenticated;