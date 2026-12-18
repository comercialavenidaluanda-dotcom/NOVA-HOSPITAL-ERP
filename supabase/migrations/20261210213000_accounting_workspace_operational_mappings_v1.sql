-- OT-013: mapas de integração e geração idempotente de lançamentos contabilísticos em rascunho.
-- A tabela de lançamentos já possui índice único por organização, origem e ID da origem.
-- Configuração dos mapas exige accounting.manage + accounting.post.
-- Geração de rascunhos não contabiliza nem movimenta fundos.
CREATE OR REPLACE FUNCTION accounting.workspace_internal(p_organization_id uuid)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v jsonb;
begin
 if auth.uid() is null or not core.is_org_member(p_organization_id) then raise exception 'ORGANIZATION_ACCESS_DENIED' using errcode='42501'; end if;
 if not (core.has_org_permission(p_organization_id,'accounting.read') or core.has_org_permission(p_organization_id,'accounting.manage') or core.has_org_permission(p_organization_id,'accounting.post')) then raise exception 'ACCOUNTING_ACCESS_DENIED' using errcode='42501'; end if;
 select jsonb_build_object(
  'can_manage',core.has_org_permission(p_organization_id,'accounting.manage'),
  'can_post',core.has_org_permission(p_organization_id,'accounting.post'),
  'can_close_period',core.has_org_permission(p_organization_id,'accounting.period.close'),
  'accounts',coalesce((select jsonb_agg(jsonb_build_object('id',a.id,'code',a.account_code,'name',a.account_name,'class',a.account_class,'normal_balance',a.normal_balance,'postable',a.is_postable,'active',a.active,'parent_id',a.parent_account_id) order by a.account_code) from accounting.accounts a where a.organization_id=p_organization_id),'[]'::jsonb),
  'operational_mappings',coalesce((select jsonb_agg(jsonb_build_object('id',m.id,'event_type',m.event_type,'debit_account_id',m.debit_account_id,'credit_account_id',m.credit_account_id,'journal_id',m.journal_id,'active',m.active) order by m.event_type) from accounting.operational_posting_mappings m where m.organization_id=p_organization_id),'[]'::jsonb),
  'periods',coalesce((select jsonb_agg(jsonb_build_object('id',p.id,'name',p.period_name,'starts_on',p.starts_on,'ends_on',p.ends_on,'status',p.status) order by p.starts_on desc) from accounting.periods p where p.organization_id=p_organization_id),'[]'::jsonb),
  'journals',coalesce((select jsonb_agg(jsonb_build_object('id',j.id,'code',j.journal_code,'name',j.journal_name,'type',j.journal_type,'active',j.active) order by j.journal_code) from accounting.journals j where j.organization_id=p_organization_id),'[]'::jsonb),
  'entries',coalesce((select jsonb_agg(jsonb_build_object('id',e.id,'number',e.entry_number,'date',e.entry_date,'description',e.description,'status',e.status,'debit',e.total_debit,'credit',e.total_credit,'journal',j.journal_name,'period',p.period_name,'created_at',e.created_at) order by e.entry_date desc,e.created_at desc) from (select * from accounting.entries where organization_id=p_organization_id order by entry_date desc,created_at desc limit 50)e join accounting.journals j on j.id=e.journal_id join accounting.periods p on p.id=e.period_id),'[]'::jsonb),
  'trial_balance',coalesce((select jsonb_agg(jsonb_build_object('account_id',a.id,'code',a.account_code,'name',a.account_name,'debit',coalesce(x.debit,0),'credit',coalesce(x.credit,0),'balance',case when a.normal_balance='debit' then coalesce(x.debit,0)-coalesce(x.credit,0) else coalesce(x.credit,0)-coalesce(x.debit,0) end) order by a.account_code) from accounting.accounts a left join (select l.account_id,sum(l.debit) debit,sum(l.credit) credit from accounting.entry_lines l join accounting.entries e on e.id=l.entry_id and e.status='posted' and e.organization_id=p_organization_id where l.organization_id=p_organization_id group by l.account_id)x on x.account_id=a.id where a.organization_id=p_organization_id and a.active),'[]'::jsonb),
  'totals',jsonb_build_object('accounts',(select count(*) from accounting.accounts where organization_id=p_organization_id and active),'drafts',(select count(*) from accounting.entries where organization_id=p_organization_id and status='draft'),'posted',(select count(*) from accounting.entries where organization_id=p_organization_id and status='posted'),'debit',(select coalesce(sum(total_debit),0) from accounting.entries where organization_id=p_organization_id and status='posted'),'credit',(select coalesce(sum(total_credit),0) from accounting.entries where organization_id=p_organization_id and status='posted'))
 ) into v;
 return v;
end $function$;