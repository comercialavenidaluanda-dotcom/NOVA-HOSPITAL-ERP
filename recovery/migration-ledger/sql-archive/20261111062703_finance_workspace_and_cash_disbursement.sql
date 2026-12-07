
create or replace function public.api_finance_workspace(p_organization_id uuid) returns jsonb language plpgsql security invoker set search_path=''
as $$ declare v jsonb;v_year integer:=(now() at time zone 'Africa/Luanda')::date::text::date;begin
 if auth.uid() is null or not core.is_org_member(p_organization_id) then raise exception 'ORGANIZATION_ACCESS_DENIED' using errcode='42501';end if;
 if not(core.has_org_permission(p_organization_id,'finance.read') or core.has_org_permission(p_organization_id,'finance.invoice.issue') or core.has_org_permission(p_organization_id,'finance.cash.open') or core.has_org_permission(p_organization_id,'finance.cash.receive')) then raise exception 'FINANCE_ACCESS_DENIED' using errcode='42501';end if;
 select jsonb_build_object(
 'currency','AOA',
 'registers',coalesce((select jsonb_agg(to_jsonb(r)-'organization_id') from finance.cash_registers r where r.organization_id=p_organization_id and r.active),'[]'::jsonb),
 'open_sessions',coalesce((select jsonb_agg(to_jsonb(s)-'organization_id') from finance.cash_sessions s where s.organization_id=p_organization_id and s.status='open' and(s.opened_by=auth.uid() or core.has_org_permission(p_organization_id,'finance.read'))),'[]'::jsonb),
 'services',coalesce((select jsonb_agg(jsonb_build_object('id',sv.id,'name',sv.name,'code',sv.service_code,'price',sv.price_amount,'currency',sv.currency) order by sv.name) from hospital.services sv where sv.organization_id=p_organization_id and sv.status='active'),'[]'::jsonb),
 'today_received',coalesce((select sum(amount) from finance.payments where organization_id=p_organization_id and status='posted' and(received_at at time zone 'Africa/Luanda')::date=(now() at time zone 'Africa/Luanda')::date),0),
 'open_invoice_total',coalesce((select sum(balance_due) from finance.invoices where organization_id=p_organization_id and status in('issued','partially_paid','overdue')),0),
 'invoices',coalesce((select jsonb_agg(jsonb_build_object('id',i.id,'number',i.invoice_number,'patient_id',i.patient_id,'customer_name',i.customer_name,'status',i.status,'total',i.total_amount,'balance',i.balance_due,'created_at',i.created_at,'issued_document_id',i.issued_document_id) order by i.created_at desc) from (select * from finance.invoices where organization_id=p_organization_id order by created_at desc limit 30)i),'[]'::jsonb),
 'recent_payments',coalesce((select jsonb_agg(jsonb_build_object('id',p.id,'amount',p.amount,'method',p.payment_method,'reference',p.payment_reference,'received_at',p.received_at,'invoice_id',p.invoice_id) order by p.received_at desc) from (select * from finance.payments where organization_id=p_organization_id order by received_at desc limit 30)p),'[]'::jsonb),
 'fiscal_ready',exists(select 1 from documents.document_templates t join documents.fiscal_series fs on fs.organization_id=t.organization_id and fs.document_type='FACTURA' and fs.fiscal_year=extract(year from(now() at time zone 'Africa/Luanda'))::integer and fs.active where t.organization_id=p_organization_id and t.document_code='FACTURA' and t.enabled)
 ) into v;return v;end $$;

create or replace function public.api_finance_cash_out(p_organization_id uuid,p_cash_session_id uuid,p_amount numeric,p_reason text)
returns jsonb language plpgsql security invoker set search_path=''
as $$ declare s finance.cash_sessions%rowtype;m finance.cash_movements%rowtype;begin
 if auth.uid() is null or not core.has_org_permission(p_organization_id,'finance.manage') then raise exception 'FINANCE_MANAGER_PERMISSION_REQUIRED' using errcode='42501';end if;
 if p_amount is null or p_amount<=0 or coalesce(length(trim(p_reason)),0)<5 then raise exception 'CASH_OUT_AMOUNT_AND_REASON_REQUIRED';end if;
 select * into s from finance.cash_sessions where id=p_cash_session_id and organization_id=p_organization_id and status='open' for update;if not found then raise exception 'OPEN_CASH_SESSION_NOT_FOUND';end if;
 insert into finance.cash_movements(organization_id,cash_session_id,movement_type,payment_method,amount,description,created_by)
 values(p_organization_id,p_cash_session_id,'cash_out','cash',p_amount,trim(p_reason),auth.uid()) returning * into m;
 return to_jsonb(m);end $$;
revoke all on function public.api_finance_cash_out(uuid,uuid,numeric,text) from public,anon;
grant execute on function public.api_finance_cash_out(uuid,uuid,numeric,text) to authenticated;
