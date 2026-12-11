-- Insurance module: align read permissions for granular operators and harden insurer decisions.
-- Applied to the official NOVA HOSPITAL ERP Supabase project.

drop policy if exists insurance_granular_read_insurers on insurance.insurers;
create policy insurance_granular_read_insurers on insurance.insurers for select to authenticated
using (core.has_org_permission(organization_id,'insurance.read') or core.has_org_permission(organization_id,'insurance.manage') or core.has_org_permission(organization_id,'insurance.claims.manage') or core.has_org_permission(organization_id,'insurance.remittances.manage'));

drop policy if exists insurance_granular_read_agreements on insurance.agreements;
create policy insurance_granular_read_agreements on insurance.agreements for select to authenticated
using (core.has_org_permission(organization_id,'insurance.read') or core.has_org_permission(organization_id,'insurance.manage') or core.has_org_permission(organization_id,'insurance.claims.manage') or core.has_org_permission(organization_id,'insurance.remittances.manage'));

drop policy if exists insurance_granular_read_coverages on insurance.patient_coverages;
create policy insurance_granular_read_coverages on insurance.patient_coverages for select to authenticated
using (core.has_org_permission(organization_id,'insurance.read') or core.has_org_permission(organization_id,'insurance.manage') or core.has_org_permission(organization_id,'insurance.claims.manage'));

drop policy if exists insurance_granular_read_preauthorizations on insurance.preauthorizations;
create policy insurance_granular_read_preauthorizations on insurance.preauthorizations for select to authenticated
using (core.has_org_permission(organization_id,'insurance.read') or core.has_org_permission(organization_id,'insurance.manage') or core.has_org_permission(organization_id,'insurance.claims.manage'));

drop policy if exists insurance_granular_read_claims on insurance.claims;
create policy insurance_granular_read_claims on insurance.claims for select to authenticated
using (core.has_org_permission(organization_id,'insurance.read') or core.has_org_permission(organization_id,'insurance.manage') or core.has_org_permission(organization_id,'insurance.claims.manage') or core.has_org_permission(organization_id,'insurance.remittances.manage'));

drop policy if exists insurance_granular_read_claim_items on insurance.claim_items;
create policy insurance_granular_read_claim_items on insurance.claim_items for select to authenticated
using (core.has_org_permission(organization_id,'insurance.read') or core.has_org_permission(organization_id,'insurance.manage') or core.has_org_permission(organization_id,'insurance.claims.manage') or core.has_org_permission(organization_id,'insurance.remittances.manage'));

drop policy if exists insurance_granular_read_remittances on insurance.remittances;
create policy insurance_granular_read_remittances on insurance.remittances for select to authenticated
using (core.has_org_permission(organization_id,'insurance.read') or core.has_org_permission(organization_id,'insurance.manage') or core.has_org_permission(organization_id,'insurance.remittances.manage'));

drop policy if exists insurance_granular_read_remittance_items on insurance.remittance_items;
create policy insurance_granular_read_remittance_items on insurance.remittance_items for select to authenticated
using (core.has_org_permission(organization_id,'insurance.read') or core.has_org_permission(organization_id,'insurance.manage') or core.has_org_permission(organization_id,'insurance.remittances.manage'));

drop policy if exists insurance_granular_read_workflow_events on insurance.workflow_events;
create policy insurance_granular_read_workflow_events on insurance.workflow_events for select to authenticated
using (core.has_org_permission(organization_id,'insurance.read') or core.has_org_permission(organization_id,'insurance.manage') or core.has_org_permission(organization_id,'insurance.claims.manage') or core.has_org_permission(organization_id,'insurance.remittances.manage'));

create or replace function insurance.workspace_internal(p_organization_id uuid)
returns jsonb language plpgsql security invoker set search_path=''
as $function$
declare v_result jsonb;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if not core.is_org_member(p_organization_id) then raise exception 'Organization access denied'; end if;
 if not (core.has_org_permission(p_organization_id,'insurance.read') or core.has_org_permission(p_organization_id,'insurance.manage') or core.has_org_permission(p_organization_id,'insurance.claims.manage') or core.has_org_permission(p_organization_id,'insurance.remittances.manage')) then
  raise exception 'Insurance workspace permission required';
 end if;
 select jsonb_build_object(
  'insurers',jsonb_build_object('total',(select count(*) from insurance.insurers i where i.organization_id=p_organization_id),'active',(select count(*) from insurance.insurers i where i.organization_id=p_organization_id and i.active)),
  'agreements',jsonb_build_object('total',(select count(*) from insurance.agreements a where a.organization_id=p_organization_id),'active',(select count(*) from insurance.agreements a where a.organization_id=p_organization_id and a.status='active')),
  'coverages',jsonb_build_object('active',(select count(*) from insurance.patient_coverages c where c.organization_id=p_organization_id and c.status='active'),'pending_verification',(select count(*) from insurance.patient_coverages c where c.organization_id=p_organization_id and c.status='pending_verification')),
  'preauthorizations',jsonb_build_object('pending',(select count(*) from insurance.preauthorizations p where p.organization_id=p_organization_id and p.status='pending'),'approved',(select count(*) from insurance.preauthorizations p where p.organization_id=p_organization_id and p.status in ('approved','partially_approved')),'rejected',(select count(*) from insurance.preauthorizations p where p.organization_id=p_organization_id and p.status='rejected')),
  'claims',jsonb_build_object('draft',(select count(*) from insurance.claims c where c.organization_id=p_organization_id and c.status='draft'),'submitted',(select count(*) from insurance.claims c where c.organization_id=p_organization_id and c.status in ('submitted','under_review')),'approved',(select count(*) from insurance.claims c where c.organization_id=p_organization_id and c.status in ('approved','partially_approved')),'outstanding_amount',(select coalesce(sum(c.claimed_amount-coalesce(c.approved_amount,0)),0) from insurance.claims c where c.organization_id=p_organization_id and c.status in ('submitted','under_review','approved','partially_approved','partially_paid'))),
  'remittances',jsonb_build_object('draft',(select count(*) from insurance.remittances r where r.organization_id=p_organization_id and r.status='draft'),'received',(select count(*) from insurance.remittances r where r.organization_id=p_organization_id and r.status='received'),'reconciled',(select count(*) from insurance.remittances r where r.organization_id=p_organization_id and r.status='reconciled'),'net_received',(select coalesce(sum(r.net_amount),0) from insurance.remittances r where r.organization_id=p_organization_id and r.status in ('received','reconciled'))),
  'read_only',true) into v_result;
 return v_result;
end;
$function$;
revoke all on function insurance.workspace_internal(uuid) from public;
grant execute on function insurance.workspace_internal(uuid) to authenticated;

create or replace function insurance.record_claim_decision_internal(p_organization_id uuid,p_claim_id uuid,p_decision_items jsonb,p_insurer_response text default null)
returns jsonb language plpgsql security invoker set search_path=''
as $function$
declare v_claim insurance.claims%rowtype; v_item jsonb; v_item_id uuid; v_approved numeric(18,2); v_reason text; v_total_approved numeric(18,2):=0; v_total_claimed numeric(18,2):=0; v_count integer:=0; v_input_count integer:=0; v_status text;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if not core.is_org_member(p_organization_id) then raise exception 'Organization access denied'; end if;
 if not (core.has_org_permission(p_organization_id,'insurance.claims.manage') or core.has_org_permission(p_organization_id,'insurance.manage')) then raise exception 'Insurance claims management permission required'; end if;
 if jsonb_typeof(p_decision_items)<>'array' or jsonb_array_length(p_decision_items)=0 then raise exception 'Decision must contain claim line items'; end if;
 select * into v_claim from insurance.claims where organization_id=p_organization_id and id=p_claim_id for update;
 if not found then raise exception 'Claim not found'; end if;
 if v_claim.status not in ('submitted','under_review') then raise exception 'Only submitted or under-review claims can receive a decision'; end if;
 select count(*) into v_count from insurance.claim_items where organization_id=p_organization_id and claim_id=p_claim_id;
 v_input_count:=jsonb_array_length(p_decision_items);
 if v_input_count<>v_count then raise exception 'Decision must contain exactly one item for every claim line'; end if;
 if exists(select 1 from jsonb_array_elements(p_decision_items) x group by x->>'item_id' having count(*)>1) then raise exception 'Duplicate claim line in decision'; end if;
 for v_item in select value from jsonb_array_elements(p_decision_items) loop
  if not (v_item ? 'item_id') or not (v_item ? 'approved_amount') then raise exception 'Each decision line requires item_id and approved_amount'; end if;
  v_item_id:=(v_item->>'item_id')::uuid; v_approved:=(v_item->>'approved_amount')::numeric; v_reason:=nullif(trim(v_item->>'rejection_reason'),'');
  update insurance.claim_items set approved_amount=v_approved,rejection_reason=v_reason
   where organization_id=p_organization_id and claim_id=p_claim_id and id=v_item_id and v_approved>=0 and v_approved<=claimed_amount and (v_approved=claimed_amount or v_reason is not null);
  if not found then raise exception 'Invalid claim line, amount, or missing rejection reason'; end if;
 end loop;
 select coalesce(sum(claimed_amount),0),coalesce(sum(approved_amount),0),count(*) into v_total_claimed,v_total_approved,v_count from insurance.claim_items where organization_id=p_organization_id and claim_id=p_claim_id;
 if exists(select 1 from insurance.claim_items where organization_id=p_organization_id and claim_id=p_claim_id and approved_amount is null) then raise exception 'Decision must cover every claim line'; end if;
 if v_total_approved>v_total_claimed then raise exception 'Approved total cannot exceed claimed total'; end if;
 v_status:=case when v_total_approved=0 then 'rejected' when v_total_approved=v_total_claimed then 'approved' else 'partially_approved' end;
 update insurance.claims set approved_amount=v_total_approved,rejected_amount=v_total_claimed-v_total_approved,status=v_status,rejection_reason=case when v_status='rejected' then coalesce(p_insurer_response,'Reclamação recusada') else null end,reviewed_by=auth.uid(),reviewed_at=now(),updated_at=now() where organization_id=p_organization_id and id=p_claim_id;
 insert into insurance.workflow_events(organization_id,entity_type,entity_id,event_type,from_status,to_status,actor_user_id,event_data)
 values(p_organization_id,'claim',p_claim_id,'insurer_decision',v_claim.status,v_status,auth.uid(),jsonb_build_object('claimed_amount',v_total_claimed,'approved_amount',v_total_approved,'rejected_amount',v_total_claimed-v_total_approved,'insurer_response',p_insurer_response));
 return jsonb_build_object('claim_id',p_claim_id,'status',v_status,'claimed_amount',v_total_claimed,'approved_amount',v_total_approved,'rejected_amount',v_total_claimed-v_total_approved,'decision_lines',v_count);
end;
$function$;
revoke all on function insurance.record_claim_decision_internal(uuid,uuid,jsonb,text) from public;
grant execute on function insurance.record_claim_decision_internal(uuid,uuid,jsonb,text) to authenticated;
