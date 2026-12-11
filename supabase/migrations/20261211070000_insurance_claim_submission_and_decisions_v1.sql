-- NOVA HOSPITAL ERP: insurer claim submission and decision workflow
create or replace function insurance.submit_claim_internal(p_organization_id uuid,p_claim_id uuid,p_insurer_reference text default null,p_due_date date default null)
returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_claim insurance.claims%rowtype;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if not core.is_org_member(p_organization_id) then raise exception 'Organization access denied'; end if;
 if not (core.has_org_permission(p_organization_id,'insurance.claims.manage') or core.has_org_permission(p_organization_id,'insurance.manage')) then raise exception 'Insurance claims management permission required'; end if;
 select * into v_claim from insurance.claims where organization_id=p_organization_id and id=p_claim_id for update;
 if not found then raise exception 'Claim not found'; end if;
 if v_claim.status<>'draft' then raise exception 'Only draft claims can be submitted'; end if;
 if not exists(select 1 from insurance.claim_items ci where ci.organization_id=p_organization_id and ci.claim_id=p_claim_id) then raise exception 'Claim has no service lines'; end if;
 update insurance.claims set status='submitted',submitted_at=now(),insurer_claim_reference=coalesce(nullif(trim(p_insurer_reference),''),insurer_claim_reference),due_date=p_due_date,updated_at=now() where organization_id=p_organization_id and id=p_claim_id;
 insert into insurance.workflow_events(organization_id,entity_type,entity_id,event_type,from_status,to_status,actor_user_id,event_data)
 values(p_organization_id,'claim',p_claim_id,'submitted','draft','submitted',auth.uid(),jsonb_build_object('insurer_reference',p_insurer_reference,'due_date',p_due_date));
 return jsonb_build_object('status','submitted','claim_id',p_claim_id,'submitted_at',now(),'external_transmission',false);
end; $$;
revoke all on function insurance.submit_claim_internal(uuid,uuid,text,date) from public;
grant execute on function insurance.submit_claim_internal(uuid,uuid,text,date) to authenticated;

create or replace function insurance.record_claim_decision_internal(p_organization_id uuid,p_claim_id uuid,p_decision_items jsonb,p_insurer_response text default null)
returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_claim insurance.claims%rowtype; v_item jsonb; v_item_id uuid; v_approved numeric(18,2); v_reason text; v_total_approved numeric(18,2):=0; v_total_claimed numeric(18,2):=0; v_count integer:=0; v_status text;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if not core.is_org_member(p_organization_id) then raise exception 'Organization access denied'; end if;
 if not (core.has_org_permission(p_organization_id,'insurance.claims.manage') or core.has_org_permission(p_organization_id,'insurance.manage')) then raise exception 'Insurance claims management permission required'; end if;
 if jsonb_typeof(p_decision_items)<>'array' or jsonb_array_length(p_decision_items)=0 then raise exception 'Decision must contain claim line items'; end if;
 select * into v_claim from insurance.claims where organization_id=p_organization_id and id=p_claim_id for update;
 if not found then raise exception 'Claim not found'; end if;
 if v_claim.status not in ('submitted','under_review') then raise exception 'Only submitted or under-review claims can receive a decision'; end if;
 for v_item in select value from jsonb_array_elements(p_decision_items) loop
  if not (v_item ? 'item_id') or not (v_item ? 'approved_amount') then raise exception 'Each decision line requires item_id and approved_amount'; end if;
  v_item_id:=(v_item->>'item_id')::uuid; v_approved:=(v_item->>'approved_amount')::numeric; v_reason:=nullif(trim(v_item->>'rejection_reason'),'');
  update insurance.claim_items set approved_amount=v_approved,rejection_reason=v_reason
   where organization_id=p_organization_id and claim_id=p_claim_id and id=v_item_id and v_approved>=0 and v_approved<=claimed_amount;
  if not found then raise exception 'Invalid claim line or approved amount exceeds claimed amount'; end if;
 end loop;
 select coalesce(sum(claimed_amount),0),coalesce(sum(approved_amount),0),count(*)
 into v_total_claimed,v_total_approved,v_count from insurance.claim_items where organization_id=p_organization_id and claim_id=p_claim_id;
 if exists(select 1 from insurance.claim_items where organization_id=p_organization_id and claim_id=p_claim_id and approved_amount is null) then raise exception 'Decision must cover every claim line'; end if;
 if v_total_approved>v_total_claimed then raise exception 'Approved total cannot exceed claimed total'; end if;
 v_status:=case when v_total_approved=0 then 'rejected' when v_total_approved=v_total_claimed then 'approved' else 'partially_approved' end;
 update insurance.claims set approved_amount=v_total_approved,rejected_amount=v_total_claimed-v_total_approved,status=v_status,rejection_reason=case when v_status='rejected' then coalesce(p_insurer_response,'Reclamação recusada') else null end,reviewed_by=auth.uid(),reviewed_at=now(),updated_at=now() where organization_id=p_organization_id and id=p_claim_id;
 insert into insurance.workflow_events(organization_id,entity_type,entity_id,event_type,from_status,to_status,actor_user_id,event_data)
 values(p_organization_id,'claim',p_claim_id,'insurer_decision',v_claim.status,v_status,auth.uid(),jsonb_build_object('claimed_amount',v_total_claimed,'approved_amount',v_total_approved,'rejected_amount',v_total_claimed-v_total_approved,'insurer_response',p_insurer_response));
 return jsonb_build_object('claim_id',p_claim_id,'status',v_status,'claimed_amount',v_total_claimed,'approved_amount',v_total_approved,'rejected_amount',v_total_claimed-v_total_approved,'decision_lines',v_count);
end; $$;
revoke all on function insurance.record_claim_decision_internal(uuid,uuid,jsonb,text) from public;
grant execute on function insurance.record_claim_decision_internal(uuid,uuid,jsonb,text) to authenticated;
