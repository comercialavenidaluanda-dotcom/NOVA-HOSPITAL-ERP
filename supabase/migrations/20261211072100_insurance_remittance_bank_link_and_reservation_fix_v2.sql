-- Reserve approved claim balances while remittances are drafts and link bank lines to remittances.
alter table accounting.bank_reconciliation_lines add column if not exists matched_insurance_remittance_id uuid;
do $$
begin
 if not exists(select 1 from pg_constraint where conname='bank_recon_insurance_remittance_fk' and conrelid='accounting.bank_reconciliation_lines'::regclass) then
  alter table accounting.bank_reconciliation_lines add constraint bank_recon_insurance_remittance_fk foreign key(organization_id,matched_insurance_remittance_id) references insurance.remittances(organization_id,id);
 end if;
end $$;
create unique index if not exists bank_recon_one_insurance_remittance on accounting.bank_reconciliation_lines(organization_id,matched_insurance_remittance_id) where matched_insurance_remittance_id is not null;
-- Replace the allocation balance check so draft remittances reserve the outstanding approved amount.
create or replace function insurance.register_insurer_remittance_internal(p_organization_id uuid,p_insurer_id uuid,p_reference text,p_remittance_date date,p_currency_code text,p_gross_amount numeric,p_deductions_amount numeric,p_bank_reference text,p_allocations jsonb)
returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_remittance_id uuid:=gen_random_uuid(); v_item jsonb; v_claim_id uuid; v_amount numeric(18,2); v_sum numeric(18,2):=0; v_net numeric(18,2); v_claim insurance.claims%rowtype;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if not core.is_org_member(p_organization_id) then raise exception 'Organization access denied'; end if;
 if not (core.has_org_permission(p_organization_id,'insurance.remittances.manage') or core.has_org_permission(p_organization_id,'insurance.manage')) then raise exception 'Insurance remittance permission required'; end if;
 if nullif(trim(p_reference),'') is null or nullif(trim(p_currency_code),'') is null then raise exception 'Remittance reference and currency are required'; end if;
 if p_gross_amount<=0 or p_deductions_amount<0 or p_deductions_amount>p_gross_amount then raise exception 'Invalid remittance amounts'; end if;
 if jsonb_typeof(p_allocations)<>'array' or jsonb_array_length(p_allocations)=0 then raise exception 'At least one claim allocation is required'; end if;
 if not exists(select 1 from insurance.insurers i where i.organization_id=p_organization_id and i.id=p_insurer_id and i.active) then raise exception 'Active insurer not found'; end if;
 v_net:=p_gross_amount-p_deductions_amount;
 for v_item in select value from jsonb_array_elements(p_allocations) loop
  v_claim_id:=(v_item->>'claim_id')::uuid; v_amount:=(v_item->>'allocated_amount')::numeric;
  if v_amount<=0 then raise exception 'Allocation must be positive'; end if;
  select * into v_claim from insurance.claims where organization_id=p_organization_id and id=v_claim_id and insurer_id=p_insurer_id for update;
  if not found then raise exception 'Claim does not belong to this insurer and organization'; end if;
  if v_claim.status not in ('approved','partially_approved','partially_paid') then raise exception 'Only approved claims can receive remittance allocations'; end if;
  if v_claim.currency_code<>upper(trim(p_currency_code)) then raise exception 'Currency mismatch between claim and remittance'; end if;
  if v_amount>coalesce(v_claim.approved_amount,0)-coalesce((select sum(ri.allocated_amount) from insurance.remittance_items ri join insurance.remittances r on r.organization_id=ri.organization_id and r.id=ri.remittance_id where ri.organization_id=p_organization_id and ri.claim_id=v_claim_id and r.status in ('draft','received','reconciled')),0) then raise exception 'Allocation exceeds the outstanding approved claim balance'; end if;
  if exists(select 1 from jsonb_array_elements(p_allocations) x where x->>'claim_id'=v_claim_id::text group by x->>'claim_id' having count(*)>1) then raise exception 'Duplicate claim allocation in remittance'; end if;
  v_sum:=v_sum+v_amount;
 end loop;
 if v_sum<>p_gross_amount then raise exception 'Sum of claim allocations must equal remittance gross amount'; end if;
 insert into insurance.remittances(id,organization_id,insurer_id,remittance_reference,remittance_date,currency_code,gross_amount,deductions_amount,net_amount,bank_reference,status,created_by) values(v_remittance_id,p_organization_id,p_insurer_id,trim(p_reference),p_remittance_date,upper(trim(p_currency_code)),p_gross_amount,p_deductions_amount,v_net,nullif(trim(p_bank_reference),''),'draft',auth.uid());
 for v_item in select value from jsonb_array_elements(p_allocations) loop insert into insurance.remittance_items(organization_id,remittance_id,claim_id,allocated_amount) values(p_organization_id,v_remittance_id,(v_item->>'claim_id')::uuid,(v_item->>'allocated_amount')::numeric); end loop;
 insert into insurance.workflow_events(organization_id,entity_type,entity_id,event_type,from_status,to_status,actor_user_id,event_data) values(p_organization_id,'remittance',v_remittance_id,'registered',null,'draft',auth.uid(),jsonb_build_object('gross_amount',p_gross_amount,'deductions_amount',p_deductions_amount,'net_amount',v_net,'allocations',jsonb_array_length(p_allocations)));
 return jsonb_build_object('remittance_id',v_remittance_id,'status','draft','gross_amount',p_gross_amount,'deductions_amount',p_deductions_amount,'net_amount',v_net,'allocation_total',v_sum);
end; $$;
revoke all on function insurance.register_insurer_remittance_internal(uuid,uuid,text,date,text,numeric,numeric,text,jsonb) from public;
grant execute on function insurance.register_insurer_remittance_internal(uuid,uuid,text,date,text,numeric,numeric,text,jsonb) to authenticated;
create or replace function insurance.reconcile_insurer_remittance_internal(p_organization_id uuid,p_remittance_id uuid,p_bank_statement_line_id uuid)
returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_rem insurance.remittances%rowtype; v_line accounting.bank_reconciliation_lines%rowtype; v_item record; v_paid numeric(18,2);
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if not core.is_org_member(p_organization_id) then raise exception 'Organization access denied'; end if;
 if not (core.has_org_permission(p_organization_id,'insurance.remittances.manage') or core.has_org_permission(p_organization_id,'insurance.manage')) then raise exception 'Insurance remittance permission required'; end if;
 if not core.has_org_permission(p_organization_id,'accounting.manage') then raise exception 'Accounting management permission required for bank reconciliation'; end if;
 select * into v_rem from insurance.remittances where organization_id=p_organization_id and id=p_remittance_id for update;
 if not found then raise exception 'Remittance not found'; end if;
 if v_rem.status<>'draft' then raise exception 'Only draft remittances can be reconciled'; end if;
 if nullif(trim(v_rem.bank_reference),'') is null then raise exception 'Bank reference is required before reconciliation'; end if;
 select * into v_line from accounting.bank_reconciliation_lines where organization_id=p_organization_id and id=p_bank_statement_line_id for update;
 if not found then raise exception 'Bank statement line not found'; end if;
 if v_line.reconciliation_status<>'unmatched' or v_line.credit_amount<=0 or v_line.debit_amount<>0 then raise exception 'Bank line must be an unmatched credit'; end if;
 if v_line.credit_amount<>v_rem.net_amount or v_line.bank_transaction_reference<>v_rem.bank_reference or v_line.transaction_date<v_rem.remittance_date then raise exception 'Bank credit does not match remittance net amount, reference or date'; end if;
 if v_line.matched_payment_order_id is not null or v_line.matched_settlement_batch_id is not null or v_line.matched_insurance_remittance_id is not null then raise exception 'Bank line is already linked to another settlement'; end if;
 update accounting.bank_reconciliation_lines set reconciliation_status='matched',matched_insurance_remittance_id=p_remittance_id,matched_by=auth.uid(),matched_at=now() where organization_id=p_organization_id and id=p_bank_statement_line_id;
 update insurance.remittances set status='reconciled',received_at=now(),confirmed_by=auth.uid(),confirmed_at=now() where organization_id=p_organization_id and id=p_remittance_id;
 for v_item in select claim_id from insurance.remittance_items where organization_id=p_organization_id and remittance_id=p_remittance_id loop
  select coalesce(sum(ri.allocated_amount),0) into v_paid from insurance.remittance_items ri join insurance.remittances r on r.organization_id=ri.organization_id and r.id=ri.remittance_id where ri.organization_id=p_organization_id and ri.claim_id=v_item.claim_id and r.status='reconciled';
  update insurance.claims set status=case when v_paid>=coalesce(approved_amount,0) then 'paid' else 'partially_paid' end,updated_at=now() where organization_id=p_organization_id and id=v_item.claim_id;
 end loop;
 insert into insurance.workflow_events(organization_id,entity_type,entity_id,event_type,from_status,to_status,actor_user_id,event_data) values(p_organization_id,'remittance',p_remittance_id,'bank_reconciled','draft','reconciled',auth.uid(),jsonb_build_object('bank_line_id',p_bank_statement_line_id,'bank_reference',v_rem.bank_reference,'net_amount',v_rem.net_amount));
 return jsonb_build_object('remittance_id',p_remittance_id,'status','reconciled','bank_line_id',p_bank_statement_line_id,'net_amount',v_rem.net_amount);
end; $$;
revoke all on function insurance.reconcile_insurer_remittance_internal(uuid,uuid,uuid) from public;
grant execute on function insurance.reconcile_insurer_remittance_internal(uuid,uuid,uuid) to authenticated;
