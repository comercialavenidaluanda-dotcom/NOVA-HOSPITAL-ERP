-- OT-012: importação manual de movimentos e conciliação bancária com ordens pagas.
create table if not exists accounting.bank_reconciliation_lines (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null references core.organizations(id) on delete restrict,
 bank_account_label text not null, statement_reference text not null, transaction_date date not null,
 description text not null, debit_amount numeric not null default 0 check(debit_amount>=0),
 credit_amount numeric not null default 0 check(credit_amount>=0), bank_transaction_reference text not null,
 matched_payment_order_id uuid, reconciliation_status text not null default 'unmatched' check(reconciliation_status in ('unmatched','matched','ignored')),
 matched_by uuid references auth.users(id), matched_at timestamptz, imported_by uuid not null references auth.users(id),
 imported_at timestamptz not null default now(), notes text,
 constraint bank_recon_line_one_side check ((debit_amount>0 and credit_amount=0) or (credit_amount>0 and debit_amount=0)),
 constraint bank_recon_line_unique_ref unique(organization_id,bank_account_label,bank_transaction_reference),
 constraint bank_recon_line_order_fk foreign key(organization_id,matched_payment_order_id) references budget.payment_orders(organization_id,id)
);
create index if not exists bank_recon_lines_org_date_idx on accounting.bank_reconciliation_lines(organization_id,transaction_date desc);
create index if not exists bank_recon_lines_order_idx on accounting.bank_reconciliation_lines(organization_id,matched_payment_order_id);
alter table accounting.bank_reconciliation_lines enable row level security;
alter table accounting.bank_reconciliation_lines force row level security;
drop policy if exists bank_recon_lines_read on accounting.bank_reconciliation_lines;
create policy bank_recon_lines_read on accounting.bank_reconciliation_lines for select to authenticated using(core.has_org_permission(organization_id,'accounting.read') or core.has_org_permission(organization_id,'accounting.manage'));
drop policy if exists bank_recon_lines_insert on accounting.bank_reconciliation_lines;
create policy bank_recon_lines_insert on accounting.bank_reconciliation_lines for insert to authenticated with check(core.has_org_permission(organization_id,'accounting.manage') and imported_by=auth.uid());
drop policy if exists bank_recon_lines_update on accounting.bank_reconciliation_lines;
create policy bank_recon_lines_update on accounting.bank_reconciliation_lines for update to authenticated using(core.has_org_permission(organization_id,'accounting.manage')) with check(core.has_org_permission(organization_id,'accounting.manage'));
grant select,insert,update on accounting.bank_reconciliation_lines to authenticated;
revoke all on accounting.bank_reconciliation_lines from anon;
create or replace function public.api_bank_reconciliation_workflow(p_action text,p_organization_id uuid,p_line_id uuid default null,p_bank_account_label text default null,p_statement_reference text default null,p_transaction_date date default null,p_description text default null,p_debit_amount numeric default 0,p_credit_amount numeric default 0,p_bank_transaction_reference text default null,p_payment_order_id uuid default null,p_notes text default null)
returns jsonb language plpgsql security invoker set search_path=public,accounting,budget,core,auth,pg_temp as $function$
declare v_user uuid:=auth.uid();v_line accounting.bank_reconciliation_lines%rowtype;v_order budget.payment_orders%rowtype;v_amount numeric;
begin
 if v_user is null then raise exception 'Autenticação obrigatória.' using errcode='28000';end if;
 if p_organization_id is null or not core.has_org_permission(p_organization_id,'accounting.manage') then raise exception 'Sem permissão para gerir conciliação bancária.' using errcode='42501';end if;
 if p_action='import_line' then
  if coalesce(length(trim(p_bank_account_label)),0)=0 or coalesce(length(trim(p_statement_reference)),0)=0 or p_transaction_date is null or coalesce(length(trim(p_description)),0)=0 or coalesce(length(trim(p_bank_transaction_reference)),0)=0 or coalesce(p_debit_amount,0)<0 or coalesce(p_credit_amount,0)<0 or not ((coalesce(p_debit_amount,0)>0 and coalesce(p_credit_amount,0)=0) or (coalesce(p_credit_amount,0)>0 and coalesce(p_debit_amount,0)=0)) then raise exception 'Dados do movimento bancário inválidos. Preencha referência, data, descrição e apenas débito ou crédito.' using errcode='22023';end if;
  insert into accounting.bank_reconciliation_lines(organization_id,bank_account_label,statement_reference,transaction_date,description,debit_amount,credit_amount,bank_transaction_reference,imported_by,notes) values(p_organization_id,trim(p_bank_account_label),trim(p_statement_reference),p_transaction_date,trim(p_description),p_debit_amount,p_credit_amount,trim(p_bank_transaction_reference),v_user,nullif(trim(p_notes),'')) returning * into v_line;
  return jsonb_build_object('success',true,'line',to_jsonb(v_line));
 elsif p_action='match_payment_order' then
  if p_line_id is null or p_payment_order_id is null then raise exception 'Movimento e ordem de pagamento são obrigatórios.' using errcode='22023';end if;
  select * into v_line from accounting.bank_reconciliation_lines where id=p_line_id and organization_id=p_organization_id for update;
  if not found or v_line.reconciliation_status<>'unmatched' then raise exception 'Movimento não encontrado ou já conciliado.' using errcode='23514';end if;
  select * into v_order from budget.payment_orders where id=p_payment_order_id and organization_id=p_organization_id for update;
  if not found or v_order.status<>'paid' then raise exception 'Apenas ordens registadas como pagas podem ser conciliadas.' using errcode='23514';end if;
  v_amount:=round(v_order.amount,2);
  if v_line.debit_amount<=0 or round(v_line.debit_amount,2)<>v_amount then raise exception 'O débito bancário não corresponde ao valor da ordem.' using errcode='23514';end if;
  if coalesce(trim(v_order.payment_reference),'')='' or v_order.payment_reference<>v_line.bank_transaction_reference then raise exception 'A referência bancária não coincide com o comprovativo registado na ordem.' using errcode='23514';end if;
  if exists(select 1 from accounting.bank_reconciliation_lines where organization_id=p_organization_id and matched_payment_order_id=v_order.id and reconciliation_status='matched') then raise exception 'Esta ordem já tem um movimento bancário conciliado.' using errcode='23505';end if;
  update accounting.bank_reconciliation_lines set matched_payment_order_id=v_order.id,reconciliation_status='matched',matched_by=v_user,matched_at=now() where id=v_line.id and organization_id=p_organization_id returning * into v_line;
  insert into budget.workflow_events(organization_id,resource_type,resource_id,event_action,from_status,to_status,actor_user_id,reason,metadata) values(p_organization_id,'payment_order',v_order.id,'bank_reconciled','paid','paid',v_user,'Movimento bancário conciliado por referência e valor',jsonb_build_object('bank_line_id',v_line.id,'bank_reference',v_line.bank_transaction_reference,'amount',v_amount));
  return jsonb_build_object('success',true,'line',to_jsonb(v_line),'payment_order_id',v_order.id);
 elsif p_action='ignore_line' then
  if p_line_id is null or coalesce(length(trim(p_notes)),0)=0 then raise exception 'Indique o movimento e o motivo para o ignorar.' using errcode='22023';end if;
  update accounting.bank_reconciliation_lines set reconciliation_status='ignored',notes=trim(p_notes),matched_by=v_user,matched_at=now() where id=p_line_id and organization_id=p_organization_id and reconciliation_status='unmatched' returning * into v_line;
  if not found then raise exception 'Só é possível ignorar movimentos ainda não conciliados.' using errcode='23514';end if;
  return jsonb_build_object('success',true,'line',to_jsonb(v_line));
 else raise exception 'Acção não reconhecida.' using errcode='22023';end if;
end;$function$;
revoke all on function public.api_bank_reconciliation_workflow(text,uuid,uuid,text,text,date,text,numeric,numeric,text,uuid,text) from public,anon;
grant execute on function public.api_bank_reconciliation_workflow(text,uuid,uuid,text,text,date,text,numeric,numeric,text,uuid,text) to authenticated;