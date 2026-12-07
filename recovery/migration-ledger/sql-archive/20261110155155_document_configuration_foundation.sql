
create schema if not exists documents;

create table if not exists documents.organization_document_settings (
  organization_id uuid primary key references core.organizations(id) on delete cascade,
  logo_url text,
  header_title text,
  header_subtitle text,
  contact_phone text,
  contact_email text,
  address_text text,
  website text,
  currency_code text not null default 'AOA',
  invoice_prefix text not null default 'FT',
  invoice_next_number bigint not null default 1 check (invoice_next_number > 0),
  invoice_tax_enabled boolean not null default false,
  tax_identifier text,
  tax_regime text,
  tax_rate numeric(7,4) check (tax_rate is null or (tax_rate >= 0 and tax_rate <= 100)),
  payment_terms text,
  footer_text text,
  authorized_signatory_name text,
  authorized_signatory_title text,
  updated_by uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists documents.document_templates (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id) on delete cascade,
  document_code text not null,
  display_name text not null,
  category text not null check (category in ('administrative','clinical','financial','transfer','report')),
  numbering_prefix text not null default 'DOC',
  next_number bigint not null default 1 check (next_number > 0),
  enabled boolean not null default true,
  paper_size text not null default 'A4' check (paper_size in ('A4','A5','LETTER')),
  orientation text not null default 'portrait' check (orientation in ('portrait','landscape')),
  template_config jsonb not null default '{}'::jsonb check (jsonb_typeof(template_config)='object'),
  version integer not null default 1 check (version > 0),
  updated_by uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (organization_id, document_code)
);

create table if not exists documents.issued_documents (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references core.organizations(id) on delete restrict,
  template_id uuid references documents.document_templates(id) on delete restrict,
  document_code text not null,
  document_number text not null,
  document_status text not null default 'issued' check (document_status in ('draft','issued','voided','superseded')),
  patient_id uuid references patient.records(id) on delete restrict,
  related_resource_type text,
  related_resource_id uuid,
  content_snapshot jsonb not null check (jsonb_typeof(content_snapshot)='object'),
  template_version integer not null,
  issued_by uuid,
  issued_at timestamptz not null default now(),
  voided_by uuid,
  voided_at timestamptz,
  void_reason text,
  unique (organization_id, document_number)
);

create index if not exists document_templates_org_category_idx on documents.document_templates(organization_id, category, enabled);
create index if not exists issued_documents_org_issued_idx on documents.issued_documents(organization_id, issued_at desc);
create index if not exists issued_documents_patient_idx on documents.issued_documents(organization_id, patient_id, issued_at desc);

alter table documents.organization_document_settings enable row level security;
alter table documents.organization_document_settings force row level security;
alter table documents.document_templates enable row level security;
alter table documents.document_templates force row level security;
alter table documents.issued_documents enable row level security;
alter table documents.issued_documents force row level security;

drop policy if exists document_settings_read on documents.organization_document_settings;
create policy document_settings_read on documents.organization_document_settings for select to authenticated
using (core.has_org_permission(organization_id, 'documents.settings.read'));
drop policy if exists document_settings_manage on documents.organization_document_settings;
create policy document_settings_manage on documents.organization_document_settings for all to authenticated
using (core.has_org_permission(organization_id, 'documents.settings.manage'))
with check (core.has_org_permission(organization_id, 'documents.settings.manage'));

drop policy if exists document_templates_read on documents.document_templates;
create policy document_templates_read on documents.document_templates for select to authenticated
using (core.has_org_permission(organization_id, 'documents.settings.read'));
drop policy if exists document_templates_manage on documents.document_templates;
create policy document_templates_manage on documents.document_templates for all to authenticated
using (core.has_org_permission(organization_id, 'documents.settings.manage'))
with check (core.has_org_permission(organization_id, 'documents.settings.manage'));

drop policy if exists issued_documents_read on documents.issued_documents;
create policy issued_documents_read on documents.issued_documents for select to authenticated
using (core.has_org_permission(organization_id, 'documents.read'));
drop policy if exists issued_documents_insert on documents.issued_documents;
create policy issued_documents_insert on documents.issued_documents for insert to authenticated
with check (core.has_org_permission(organization_id, 'documents.issue') and issued_by = auth.uid());
-- Emitted documents are immutable through normal client roles; cancellation will be handled by a dedicated audited RPC.

grant usage on schema documents to authenticated;
grant select, insert, update on documents.organization_document_settings to authenticated;
grant select, insert, update on documents.document_templates to authenticated;
grant select, insert on documents.issued_documents to authenticated;

insert into core.permissions(permission_code, domain, description)
values
 ('documents.settings.read','documents','Consultar definições de documentos e faturação'),
 ('documents.settings.manage','documents','Configurar modelos, numeração e parâmetros de faturação'),
 ('documents.read','documents','Consultar documentos institucionais emitidos'),
 ('documents.issue','documents','Emitir documentos institucionais autorizados'),
 ('reports.read','reports','Consultar relatórios institucionais'),
 ('reports.export','reports','Exportar relatórios institucionais')
on conflict (permission_code) do nothing;

insert into core.role_permissions(role_id, permission_id)
select r.id, p.id
from core.roles r
join core.permissions p on p.permission_code in ('documents.settings.read','documents.settings.manage','documents.read','documents.issue','reports.read','reports.export')
where r.role_key in ('group_owner','institution_admin','hospital_admin')
on conflict do nothing;

create or replace function public.api_get_document_configuration(p_organization_id uuid)
returns jsonb
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare v_result jsonb;
begin
  if auth.uid() is null or not core.has_org_permission(p_organization_id, 'documents.settings.read') then
    raise exception 'PERMISSION_DENIED' using errcode='42501';
  end if;
  select jsonb_build_object(
    'settings', coalesce((select to_jsonb(s) - 'organization_id' - 'updated_by' from documents.organization_document_settings s where s.organization_id=p_organization_id),'{}'::jsonb),
    'templates', coalesce((select jsonb_agg(to_jsonb(t) - 'organization_id' - 'updated_by' order by t.category,t.display_name) from documents.document_templates t where t.organization_id=p_organization_id),'[]'::jsonb)
  ) into v_result;
  return v_result;
end;
$$;

create or replace function public.api_save_document_settings(p_organization_id uuid, p_settings jsonb)
returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare v_row documents.organization_document_settings;
begin
  if auth.uid() is null or not core.has_org_permission(p_organization_id, 'documents.settings.manage') then
    raise exception 'PERMISSION_DENIED' using errcode='42501';
  end if;
  if jsonb_typeof(p_settings) <> 'object' then raise exception 'INVALID_SETTINGS'; end if;
  insert into documents.organization_document_settings(
    organization_id,logo_url,header_title,header_subtitle,contact_phone,contact_email,address_text,website,
    currency_code,invoice_prefix,invoice_next_number,invoice_tax_enabled,tax_identifier,tax_regime,tax_rate,
    payment_terms,footer_text,authorized_signatory_name,authorized_signatory_title,updated_by,updated_at
  ) values (
    p_organization_id,
    nullif(p_settings->>'logo_url',''),nullif(p_settings->>'header_title',''),nullif(p_settings->>'header_subtitle',''),
    nullif(p_settings->>'contact_phone',''),nullif(p_settings->>'contact_email',''),nullif(p_settings->>'address_text',''),nullif(p_settings->>'website',''),
    coalesce(nullif(p_settings->>'currency_code',''),'AOA'),
    coalesce(nullif(p_settings->>'invoice_prefix',''),'FT'),
    greatest(coalesce(nullif(p_settings->>'invoice_next_number','')::bigint,1),1),
    coalesce((p_settings->>'invoice_tax_enabled')::boolean,false),
    nullif(p_settings->>'tax_identifier',''),nullif(p_settings->>'tax_regime',''),
    nullif(p_settings->>'tax_rate','')::numeric,
    nullif(p_settings->>'payment_terms',''),nullif(p_settings->>'footer_text',''),
    nullif(p_settings->>'authorized_signatory_name',''),nullif(p_settings->>'authorized_signatory_title',''),
    auth.uid(),now()
  )
  on conflict (organization_id) do update set
    logo_url=excluded.logo_url,header_title=excluded.header_title,header_subtitle=excluded.header_subtitle,
    contact_phone=excluded.contact_phone,contact_email=excluded.contact_email,address_text=excluded.address_text,
    website=excluded.website,currency_code=excluded.currency_code,invoice_prefix=excluded.invoice_prefix,
    invoice_next_number=excluded.invoice_next_number,invoice_tax_enabled=excluded.invoice_tax_enabled,
    tax_identifier=excluded.tax_identifier,tax_regime=excluded.tax_regime,tax_rate=excluded.tax_rate,
    payment_terms=excluded.payment_terms,footer_text=excluded.footer_text,
    authorized_signatory_name=excluded.authorized_signatory_name,authorized_signatory_title=excluded.authorized_signatory_title,
    updated_by=auth.uid(),updated_at=now()
  returning * into v_row;

  insert into audit.audit_events(organization_id,actor_user_id,event_type,action,resource_type,resource_id,purpose,metadata)
  values (p_organization_id,auth.uid(),'document_configuration','updated','document_settings',p_organization_id,'Actualizar definições institucionais de documentos',
    jsonb_build_object('currency_code',v_row.currency_code,'invoice_prefix',v_row.invoice_prefix,'tax_enabled',v_row.invoice_tax_enabled));
  return to_jsonb(v_row) - 'organization_id' - 'updated_by';
end;
$$;

create or replace function public.api_save_document_template(
 p_organization_id uuid,p_document_code text,p_display_name text,p_category text,p_numbering_prefix text,
 p_next_number bigint,p_enabled boolean,p_paper_size text,p_orientation text,p_template_config jsonb
)
returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare v_row documents.document_templates;
begin
 if auth.uid() is null or not core.has_org_permission(p_organization_id,'documents.settings.manage') then
   raise exception 'PERMISSION_DENIED' using errcode='42501';
 end if;
 if coalesce(length(trim(p_document_code)),0)<2 or coalesce(length(trim(p_display_name)),0)<3 then raise exception 'INVALID_DOCUMENT_TEMPLATE'; end if;
 if p_category not in ('administrative','clinical','financial','transfer','report') then raise exception 'INVALID_DOCUMENT_CATEGORY'; end if;
 if p_next_number<1 or jsonb_typeof(coalesce(p_template_config,'{}'::jsonb))<>'object' then raise exception 'INVALID_DOCUMENT_CONFIGURATION'; end if;
 insert into documents.document_templates(organization_id,document_code,display_name,category,numbering_prefix,next_number,enabled,paper_size,orientation,template_config,updated_by)
 values(p_organization_id,upper(trim(p_document_code)),trim(p_display_name),p_category,coalesce(nullif(trim(p_numbering_prefix),''),'DOC'),p_next_number,coalesce(p_enabled,true),coalesce(p_paper_size,'A4'),coalesce(p_orientation,'portrait'),coalesce(p_template_config,'{}'::jsonb),auth.uid())
 on conflict(organization_id,document_code) do update set
 display_name=excluded.display_name,category=excluded.category,numbering_prefix=excluded.numbering_prefix,
 next_number=excluded.next_number,enabled=excluded.enabled,paper_size=excluded.paper_size,orientation=excluded.orientation,
 template_config=excluded.template_config,version=documents.document_templates.version+1,updated_by=auth.uid(),updated_at=now()
 returning * into v_row;
 insert into audit.audit_events(organization_id,actor_user_id,event_type,action,resource_type,resource_id,purpose,metadata)
 values(p_organization_id,auth.uid(),'document_template','upserted','document_template',v_row.id,'Configurar modelo de documento',
 jsonb_build_object('document_code',v_row.document_code,'category',v_row.category,'version',v_row.version,'enabled',v_row.enabled));
 return to_jsonb(v_row)-'organization_id'-'updated_by';
end;
$$;

revoke all on function public.api_get_document_configuration(uuid) from public;
revoke all on function public.api_save_document_settings(uuid,jsonb) from public;
revoke all on function public.api_save_document_template(uuid,text,text,text,text,bigint,boolean,text,text,jsonb) from public;
grant execute on function public.api_get_document_configuration(uuid) to authenticated;
grant execute on function public.api_save_document_settings(uuid,jsonb) to authenticated;
grant execute on function public.api_save_document_template(uuid,text,text,text,text,bigint,boolean,text,text,jsonb) to authenticated;
