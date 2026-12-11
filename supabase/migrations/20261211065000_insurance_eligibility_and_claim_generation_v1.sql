-- NOVA HOSPITAL ERP: insurance eligibility and invoice-based claim drafts
insert into core.permissions(permission_code,description,domain) values
('insurance.read','Consultar seguradoras, coberturas, pré-autorizações e reclamações','insurance'),
('insurance.manage','Gerir seguradoras, convenções e coberturas','insurance'),
('insurance.claims.manage','Gerir pré-autorizações e reclamações às seguradoras','insurance'),
('insurance.remittances.manage','Gerir remessas e reconciliação de seguradoras','insurance')
on conflict (permission_code) do nothing;

create or replace function insurance.check_patient_eligibility_internal(p_organization_id uuid,p_patient_id uuid,p_service_date date default current_date,p_agreement_id uuid default null)
returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_result jsonb;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if not core.is_org_member(p_organization_id) then raise exception 'Organization access denied'; end if;
 if not (core.has_org_permission(p_organization_id,'insurance.read') or core.has_org_permission(p_organization_id,'insurance.manage') or core.has_org_permission(p_organization_id,'insurance.claims.manage')) then raise exception 'Insurance permission required'; end if;
 if not exists(select 1 from patient.records p where p.organization_id=p_organization_id and p.id=p_patient_id and p.record_status='active') then raise exception 'Active patient record not found'; end if;
 select coalesce(jsonb_agg(jsonb_build_object('coverage_id',c.id,'policy_number',c.policy_number,'beneficiary_number',c.beneficiary_number,'insurer_id',i.id,'insurer_name',i.legal_name,'agreement_id',a.id,'agreement_number',a.agreement_number,'agreement_name',a.agreement_name,'coverage_percent',coalesce(c.coverage_percent,a.default_coverage_percent),'currency_code',c.currency_code,'annual_limit',c.annual_limit,'eligible',(i.active and a.status='active' and c.status='active' and a.starts_on<=p_service_date and (a.ends_on is null or a.ends_on>=p_service_date) and c.starts_on<=p_service_date and (c.ends_on is null or c.ends_on>=p_service_date)),'reason',case when not i.active then 'Seguradora inactiva' when a.status<>'active' then 'Convenção não activa' when c.status<>'active' then 'Cobertura não activa' when a.starts_on>p_service_date or (a.ends_on is not null and a.ends_on<p_service_date) then 'Convenção fora da validade' when c.starts_on>p_service_date or (c.ends_on is not null and c.ends_on<p_service_date) then 'Apólice fora da validade' else null end) order by i.legal_name,a.agreement_name),'[]'::jsonb)
 into v_result from insurance.patient_coverages c join insurance.agreements a on a.organization_id=c.organization_id and a.id=c.agreement_id join insurance.insurers i on i.organization_id=a.organization_id and i.id=a.insurer_id
 where c.organization_id=p_organization_id and c.patient_id=p_patient_id and (p_agreement_id is null or a.id=p_agreement_id);
 return jsonb_build_object('patient_id',p_patient_id,'service_date',p_service_date,'coverages',v_result,'eligible_count',(select count(*) from insurance.patient_coverages c join insurance.agreements a on a.organization_id=c.organization_id and a.id=c.agreement_id join insurance.insurers i on i.organization_id=a.organization_id and i.id=a.insurer_id where c.organization_id=p_organization_id and c.patient_id=p_patient_id and (p_agreement_id is null or a.id=p_agreement_id) and c.status='active' and a.status='active' and i.active and c.starts_on<=p_service_date and (c.ends_on is null or c.ends_on>=p_service_date) and a.starts_on<=p_service_date and (a.ends_on is null or a.ends_on>=p_service_date)));
end; $$;
revoke all on function insurance.check_patient_eligibility_internal(uuid,uuid,date,uuid) from public;
grant execute on function insurance.check_patient_eligibility_internal(uuid,uuid,date,uuid) to authenticated;

create or replace function insurance.create_claim_from_invoice_internal(p_organization_id uuid,p_invoice_id uuid,p_agreement_id uuid,p_coverage_id uuid,p_preauthorization_id uuid default null)
returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_invoice finance.invoices%rowtype; v_agreement insurance.agreements%rowtype; v_coverage insurance.patient_coverages%rowtype; v_claim_id uuid; v_claim_number text; v_percent numeric(5,2); v_claimed numeric(18,2); v_existing uuid; v_item_count integer;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if not core.is_org_member(p_organization_id) then raise exception 'Organization access denied'; end if;
 if not (core.has_org_permission(p_organization_id,'insurance.claims.manage') or core.has_org_permission(p_organization_id,'insurance.manage')) then raise exception 'Insurance claims management permission required'; end if;
 select * into v_invoice from finance.invoices where organization_id=p_organization_id and id=p_invoice_id for update;
 if not found then raise exception 'Invoice not found'; end if;
 if v_invoice.status not in ('issued','partially_paid','paid') or v_invoice.invoice_type not in ('invoice','invoice_receipt') then raise exception 'Only issued invoices can be submitted as insurance claims'; end if;
 if v_invoice.patient_id is null then raise exception 'Invoice has no patient'; end if;
 select * into v_agreement from insurance.agreements where organization_id=p_organization_id and id=p_agreement_id for share;
 if not found or v_agreement.status<>'active' or v_agreement.starts_on>v_invoice.issue_date or (v_agreement.ends_on is not null and v_agreement.ends_on<v_invoice.issue_date) then raise exception 'Agreement is not active for invoice date'; end if;
 select * into v_coverage from insurance.patient_coverages where organization_id=p_organization_id and id=p_coverage_id and patient_id=v_invoice.patient_id and agreement_id=p_agreement_id for share;
 if not found or v_coverage.status<>'active' or v_coverage.starts_on>v_invoice.issue_date or (v_coverage.ends_on is not null and v_coverage.ends_on<v_invoice.issue_date) then raise exception 'Patient coverage is not valid for this invoice'; end if;
 if v_coverage.currency_code<>v_invoice.currency_code or v_agreement.currency_code<>v_invoice.currency_code then raise exception 'Invoice and insurance agreement currencies do not match'; end if;
 if not exists(select 1 from patient.records p where p.organization_id=p_organization_id and p.id=v_invoice.patient_id and p.record_status='active') then raise exception 'Active patient record not found'; end if;
 if p_preauthorization_id is not null and not exists(select 1 from insurance.preauthorizations pa where pa.organization_id=p_organization_id and pa.id=p_preauthorization_id and pa.patient_id=v_invoice.patient_id and pa.agreement_id=p_agreement_id and pa.status in ('approved','partially_approved') and (pa.invoice_id is null or pa.invoice_id=p_invoice_id) and pa.service_date<=v_invoice.issue_date and (pa.valid_until is null or pa.valid_until>=v_invoice.issue_date)) then raise exception 'Preauthorization is not valid for this invoice'; end if;
 v_percent:=coalesce(v_coverage.coverage_percent,v_agreement.default_coverage_percent);
 v_claim_number:='CLM-'||v_invoice.invoice_number;
 select id into v_existing from insurance.claims where organization_id=p_organization_id and claim_number=v_claim_number;
 if v_existing is not null then return jsonb_build_object('status','already_exists','claim_id',v_existing,'claim_number',v_claim_number); end if;
 select coalesce(sum(round(ii.line_total*v_percent/100,2)),0),count(*) into v_claimed,v_item_count from finance.invoice_items ii where ii.organization_id=p_organization_id and ii.invoice_id=p_invoice_id;
 if v_item_count=0 or v_claimed<=0 then raise exception 'Invoice has no eligible line items or covered amount'; end if;
 v_claim_id:=gen_random_uuid();
 insert into insurance.claims(id,organization_id,insurer_id,agreement_id,coverage_id,patient_id,invoice_id,preauthorization_id,claim_number,service_date,claimed_amount,currency_code,status,created_by)
 values(v_claim_id,p_organization_id,v_agreement.insurer_id,p_agreement_id,p_coverage_id,v_invoice.patient_id,p_invoice_id,p_preauthorization_id,v_claim_number,v_invoice.issue_date,v_claimed,v_invoice.currency_code,'draft',auth.uid());
 insert into insurance.claim_items(organization_id,claim_id,invoice_item_id,service_description,quantity,claimed_amount)
 select p_organization_id,v_claim_id,ii.id,ii.description,ii.quantity,round(ii.line_total*v_percent/100,2) from finance.invoice_items ii where ii.organization_id=p_organization_id and ii.invoice_id=p_invoice_id and ii.line_total>0;
 insert into insurance.workflow_events(organization_id,entity_type,entity_id,event_type,to_status,actor_user_id,event_data)
 values(p_organization_id,'claim',v_claim_id,'created_from_invoice','draft',auth.uid(),jsonb_build_object('invoice_id',p_invoice_id,'coverage_percent',v_percent,'currency_code',v_invoice.currency_code));
 return jsonb_build_object('status','draft_created','claim_id',v_claim_id,'claim_number',v_claim_number,'claimed_amount',v_claimed,'currency_code',v_invoice.currency_code,'line_items',v_item_count,'submitted_automatically',false);
end; $$;
revoke all on function insurance.create_claim_from_invoice_internal(uuid,uuid,uuid,uuid,uuid) from public;
grant execute on function insurance.create_claim_from_invoice_internal(uuid,uuid,uuid,uuid,uuid) to authenticated;
