
create or replace function documents.issue_document_internal(p_organization_id uuid,p_document_code text,p_patient_id uuid,p_related_resource_type text,p_related_resource_id uuid,p_content jsonb)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_template documents.document_templates%rowtype;v_series documents.fiscal_series%rowtype;v_settings documents.organization_document_settings%rowtype;v_sequence bigint;v_year integer;v_number text;v_series_id uuid;v_series_code text;v_snapshot jsonb;v_id uuid;v_agt_status text:='not_applicable';v_has_full_issue_permission boolean;v_finance_permission boolean;
begin
 if auth.uid() is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000';end if;
 if p_organization_id is null or coalesce(length(trim(p_document_code)),0)<2 or jsonb_typeof(p_content)<>'object' then raise exception 'INVALID_DOCUMENT_PAYLOAD' using errcode='22023';end if;
 if p_patient_id is not null and not exists(select 1 from patient.records pr where pr.id=p_patient_id and pr.organization_id=p_organization_id) then raise exception 'PATIENT_NOT_IN_ORGANIZATION' using errcode='23503';end if;
 select * into v_template from documents.document_templates t where t.organization_id=p_organization_id and t.document_code=upper(trim(p_document_code)) and t.enabled for update;
 if not found then raise exception 'DOCUMENT_TEMPLATE_NOT_FOUND_OR_DISABLED' using errcode='P0002';end if;
 v_has_full_issue_permission:=core.has_org_permission(p_organization_id,'documents.issue');
 v_finance_permission:=v_template.category='financial' and core.has_org_permission(p_organization_id,'finance.invoice.issue');
 if not v_has_full_issue_permission and not v_finance_permission and not(v_template.category<>'financial' and core.has_org_permission(p_organization_id,'reception.queue.manage')) then raise exception 'PERMISSION_DENIED' using errcode='42501';end if;
 select * into v_settings from documents.organization_document_settings s where s.organization_id=p_organization_id;
 if v_template.category='financial' then
  if not(v_has_full_issue_permission or v_finance_permission) then raise exception 'FISCAL_DOCUMENT_ISSUE_PERMISSION_REQUIRED' using errcode='42501';end if;
  if nullif(p_content->>'fiscal_document_type','') is null or nullif(p_content->>'fiscal_series_code','') is null then raise exception 'FISCAL_SERIES_REQUIRED' using errcode='22023';end if;
  v_year:=coalesce(nullif(p_content->>'fiscal_year','')::integer,extract(year from(now() at time zone coalesce(v_settings.timezone_name,'Africa/Luanda')))::integer);
  select * into v_series from documents.fiscal_series fs where fs.organization_id=p_organization_id and fs.document_type=p_content->>'fiscal_document_type' and fs.series_code=upper(trim(p_content->>'fiscal_series_code')) and fs.fiscal_year=v_year and fs.active for update;
  if not found then raise exception 'ACTIVE_FISCAL_SERIES_NOT_FOUND' using errcode='P0002';end if;
  v_sequence:=v_series.next_number;v_series_id:=v_series.id;v_series_code:=v_series.series_code;v_number:=v_series.series_code||'/'||v_year::text||'/'||lpad(v_sequence::text,6,'0');
  update documents.fiscal_series set next_number=next_number+1,updated_at=now(),updated_by=auth.uid() where id=v_series.id;v_agt_status:='pending';
 else
  v_sequence:=v_template.next_number;v_year:=extract(year from(now() at time zone coalesce(v_settings.timezone_name,'Africa/Luanda')))::integer;v_series_code:=v_template.numbering_prefix;v_number:=v_template.numbering_prefix||'/'||v_year::text||'/'||lpad(v_sequence::text,6,'0');
  update documents.document_templates set next_number=next_number+1,updated_at=now(),updated_by=auth.uid() where id=v_template.id;
 end if;
 v_snapshot:=jsonb_build_object('organization_id',p_organization_id,'document_code',v_template.document_code,'document_name',v_template.display_name,'category',v_template.category,'document_number',v_number,'issued_at',now(),'template_version',v_template.version,'template_config',v_template.template_config,'paper_size',v_template.paper_size,'orientation',v_template.orientation,'institution',coalesce(to_jsonb(v_settings)-'organization_id'-'updated_by','{}'::jsonb),'content',p_content);
 insert into documents.issued_documents(organization_id,template_id,document_code,document_number,document_status,patient_id,related_resource_type,related_resource_id,content_snapshot,template_version,issued_by,issued_at,series_id,fiscal_year,series_code,sequence_number,document_hash,agt_transmission_status)
 values(p_organization_id,v_template.id,v_template.document_code,v_number,'issued',p_patient_id,nullif(trim(p_related_resource_type),''),p_related_resource_id,v_snapshot,v_template.version,auth.uid(),now(),v_series_id,case when v_template.category='financial' then v_year else null end,case when v_template.category='financial' then v_series_code else null end,v_sequence,md5(v_snapshot::text),v_agt_status) returning id into v_id;
 insert into audit.audit_events(organization_id,actor_user_id,event_type,action,resource_type,resource_id,purpose,metadata)
 values(p_organization_id,auth.uid(),'document_issued','issued','issued_document',v_id,'Emissão de documento institucional',jsonb_build_object('document_code',v_template.document_code,'document_number',v_number,'category',v_template.category,'patient_id',p_patient_id,'related_resource_type',p_related_resource_type,'related_resource_id',p_related_resource_id,'agt_transmission_status',v_agt_status));
 return jsonb_build_object('id',v_id,'document_code',v_template.document_code,'document_number',v_number,'document_status','issued','issued_at',now(),'agt_transmission_status',v_agt_status,'content_snapshot',v_snapshot);
end $$;

create or replace function public.api_finance_finalize_invoice(p_organization_id uuid,p_invoice_id uuid,p_fiscal_series_code text)
returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_invoice finance.invoices%rowtype;v_document jsonb;v_content jsonb;v_items jsonb;v_patient jsonb;
begin
 if auth.uid() is null or not core.has_org_permission(p_organization_id,'finance.invoice.issue') then raise exception 'INVOICE_ISSUE_PERMISSION_REQUIRED' using errcode='42501';end if;
 select * into v_invoice from finance.invoices where id=p_invoice_id and organization_id=p_organization_id and status='draft' for update;
 if not found then raise exception 'DRAFT_INVOICE_NOT_FOUND';end if;
 if not exists(select 1 from documents.document_templates where organization_id=p_organization_id and document_code='FACTURA' and enabled) then raise exception 'INVOICE_TEMPLATE_DISABLED_CONFIGURE_FISCAL_PROFILE';end if;
 select coalesce(jsonb_agg(jsonb_build_object('description',i.description,'quantity',i.quantity,'unit_price',i.unit_price,'discount',i.discount_amount,'tax_rate',i.tax_rate,'subtotal',i.line_subtotal,'tax',i.line_tax,'total',i.line_total) order by i.created_at),'[]'::jsonb) into v_items from finance.invoice_items i where i.organization_id=p_organization_id and i.invoice_id=p_invoice_id;
 if jsonb_array_length(v_items)=0 then raise exception 'INVOICE_REQUIRES_ITEMS';end if;
 if v_invoice.patient_id is not null then select jsonb_build_object('patient_id',r.id,'patient_number',r.patient_number,'patient_name',r.full_name) into v_patient from patient.records r where r.id=v_invoice.patient_id and r.organization_id=p_organization_id;end if;
 v_content:=jsonb_build_object('fiscal_document_type','FACTURA','fiscal_series_code',upper(trim(p_fiscal_series_code)),'customer_name',v_invoice.customer_name,'customer_nif',v_invoice.customer_tax_id,'currency','AOA','subtotal',v_invoice.subtotal,'tax_total',v_invoice.tax_total,'total_amount',v_invoice.total_amount,'items',v_items,'notes',v_invoice.notes,'patient',v_patient,'finance_invoice_id',v_invoice.id);
 v_document:=documents.issue_document_internal(p_organization_id,'FACTURA',v_invoice.patient_id,'finance_invoice',v_invoice.id,v_content);
 update finance.invoices set issued_document_id=(v_document->>'id')::uuid,invoice_number=v_document->>'document_number',status='issued',issue_date=(now() at time zone 'Africa/Luanda')::date,updated_at=now() where id=v_invoice.id returning * into v_invoice;
 return jsonb_build_object('invoice',to_jsonb(v_invoice),'document',v_document);
end $$;
revoke all on function public.api_finance_finalize_invoice(uuid,uuid,text) from public,anon;
grant execute on function public.api_finance_finalize_invoice(uuid,uuid,text) to authenticated;
