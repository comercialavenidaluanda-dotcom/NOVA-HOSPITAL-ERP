
create table if not exists core.organization_preferences (
 organization_id uuid primary key references core.organizations(id) on delete cascade,
 brand_primary_color text not null default '#17324D',
 brand_secondary_color text not null default '#0F766E',
 brand_accent_color text not null default '#E9A23B',
 interface_theme text not null default 'light',
 date_format text not null default 'DD/MM/YYYY',
 time_format text not null default '24h',
 locale text not null default 'pt-AO',
 logo_object_path text,
 updated_by uuid,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 constraint organization_preferences_theme_check check(interface_theme in ('light','dark','system')),
 constraint organization_preferences_date_check check(date_format in ('DD/MM/YYYY','YYYY-MM-DD','MM/DD/YYYY')),
 constraint organization_preferences_time_check check(time_format in ('24h','12h')),
 constraint organization_preferences_primary_color_check check(brand_primary_color ~ '^#[0-9A-Fa-f]{6}$'),
 constraint organization_preferences_secondary_color_check check(brand_secondary_color ~ '^#[0-9A-Fa-f]{6}$'),
 constraint organization_preferences_accent_color_check check(brand_accent_color ~ '^#[0-9A-Fa-f]{6}$')
);
alter table core.organization_preferences enable row level security;
drop policy if exists organization_preferences_read on core.organization_preferences;
create policy organization_preferences_read on core.organization_preferences for select to authenticated using(core.has_org_permission(organization_id,'documents.settings.read') or core.has_org_permission(organization_id,'org.manage'));
drop policy if exists organization_preferences_manage on core.organization_preferences;
create policy organization_preferences_manage on core.organization_preferences for all to authenticated using(core.has_org_permission(organization_id,'documents.settings.manage') or core.has_org_permission(organization_id,'org.manage')) with check(core.has_org_permission(organization_id,'documents.settings.manage') or core.has_org_permission(organization_id,'org.manage'));
grant select,insert,update on core.organization_preferences to authenticated;

create or replace function core.get_organization_preferences(p_organization_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $fn$
declare v jsonb;
begin
 if auth.uid() is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000'; end if;
 if not (core.has_org_permission(p_organization_id,'documents.settings.read') or core.has_org_permission(p_organization_id,'org.manage')) then
  raise exception 'PERMISSION_DENIED' using errcode='42501';
 end if;
 insert into core.organization_preferences(organization_id) values(p_organization_id) on conflict do nothing;
 select to_jsonb(p) into v from core.organization_preferences p where p.organization_id=p_organization_id;
 return v;
end;$fn$;

create or replace function core.save_organization_preferences(p_organization_id uuid,p_preferences jsonb)
returns jsonb language plpgsql security definer set search_path=''
as $fn$
declare v_primary text;v_secondary text;v_accent text;v_theme text;v_date text;v_time text;v_locale text;v_logo text;v_result jsonb;
begin
 if auth.uid() is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000'; end if;
 if not (core.has_org_permission(p_organization_id,'documents.settings.manage') or core.has_org_permission(p_organization_id,'org.manage')) then
  raise exception 'PERMISSION_DENIED' using errcode='42501';
 end if;
 if jsonb_typeof(p_preferences)<>'object' then raise exception 'INVALID_PREFERENCES' using errcode='22023'; end if;
 v_primary:=coalesce(p_preferences->>'brand_primary_color','#17324D');
 v_secondary:=coalesce(p_preferences->>'brand_secondary_color','#0F766E');
 v_accent:=coalesce(p_preferences->>'brand_accent_color','#E9A23B');
 v_theme:=coalesce(p_preferences->>'interface_theme','light');
 v_date:=coalesce(p_preferences->>'date_format','DD/MM/YYYY');
 v_time:=coalesce(p_preferences->>'time_format','24h');
 v_locale:=coalesce(p_preferences->>'locale','pt-AO');
 v_logo:=nullif(p_preferences->>'logo_object_path','');
 if v_primary !~ '^#[0-9A-Fa-f]{6}$' or v_secondary !~ '^#[0-9A-Fa-f]{6}$' or v_accent !~ '^#[0-9A-Fa-f]{6}$' then raise exception 'INVALID_BRAND_COLOR' using errcode='22023'; end if;
 if v_theme not in ('light','dark','system') or v_date not in ('DD/MM/YYYY','YYYY-MM-DD','MM/DD/YYYY') or v_time not in ('24h','12h') then raise exception 'INVALID_DISPLAY_PREFERENCE' using errcode='22023'; end if;
 if v_locale not in ('pt-AO','pt-PT','pt-BR','en') then raise exception 'INVALID_LOCALE' using errcode='22023'; end if;
 if v_logo is not null and (v_logo !~ ('^'||p_organization_id::text||'/branding/logo-[A-Za-z0-9._-]+$')) then raise exception 'INVALID_LOGO_PATH' using errcode='22023'; end if;
 insert into core.organization_preferences(organization_id,brand_primary_color,brand_secondary_color,brand_accent_color,interface_theme,date_format,time_format,locale,logo_object_path,updated_by,updated_at)
 values(p_organization_id,v_primary,v_secondary,v_accent,v_theme,v_date,v_time,v_locale,v_logo,auth.uid(),now())
 on conflict(organization_id) do update set brand_primary_color=excluded.brand_primary_color,brand_secondary_color=excluded.brand_secondary_color,brand_accent_color=excluded.brand_accent_color,interface_theme=excluded.interface_theme,date_format=excluded.date_format,time_format=excluded.time_format,locale=excluded.locale,logo_object_path=excluded.logo_object_path,updated_by=auth.uid(),updated_at=now();
 insert into audit.audit_events(organization_id,actor_user_id,event_type,action,resource_type,resource_id,purpose,metadata)
 values(p_organization_id,auth.uid(),'organization_preferences_updated','updated','organization_preferences',p_organization_id,'Actualização das definições institucionais',
 jsonb_build_object('theme',v_theme,'primary_color',v_primary,'secondary_color',v_secondary,'accent_color',v_accent,'locale',v_locale,'logo_updated',v_logo is not null));
 select to_jsonb(p) into v_result from core.organization_preferences p where p.organization_id=p_organization_id;
 return v_result;
end;$fn$;

create or replace function public.api_get_organization_preferences(p_organization_id uuid)
returns jsonb language sql set search_path='' as $fn$ select core.get_organization_preferences($1); $fn$;
create or replace function public.api_save_organization_preferences(p_organization_id uuid,p_preferences jsonb)
returns jsonb language sql set search_path='' as $fn$ select core.save_organization_preferences($1,$2); $fn$;
revoke all on function core.get_organization_preferences(uuid) from public,anon;
revoke all on function core.save_organization_preferences(uuid,jsonb) from public,anon;
revoke all on function public.api_get_organization_preferences(uuid) from public,anon;
revoke all on function public.api_save_organization_preferences(uuid,jsonb) from public,anon;
grant execute on function core.get_organization_preferences(uuid) to authenticated;
grant execute on function core.save_organization_preferences(uuid,jsonb) to authenticated;
grant execute on function public.api_get_organization_preferences(uuid) to authenticated;
grant execute on function public.api_save_organization_preferences(uuid,jsonb) to authenticated;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('organization-assets','organization-assets',false,2097152,array['image/png','image/jpeg','image/webp','image/svg+xml'])
on conflict(id) do update set public=false,file_size_limit=2097152,allowed_mime_types=array['image/png','image/jpeg','image/webp','image/svg+xml'];

drop policy if exists organization_assets_read on storage.objects;
create policy organization_assets_read on storage.objects for select to authenticated using(bucket_id='organization-assets' and (storage.foldername(name))[1] is not null and (core.has_org_permission(((storage.foldername(name))[1])::uuid,'documents.settings.read') or core.has_org_permission(((storage.foldername(name))[1])::uuid,'org.manage')));
drop policy if exists organization_assets_insert on storage.objects;
create policy organization_assets_insert on storage.objects for insert to authenticated with check(bucket_id='organization-assets' and (storage.foldername(name))[1] is not null and (core.has_org_permission(((storage.foldername(name))[1])::uuid,'documents.settings.manage') or core.has_org_permission(((storage.foldername(name))[1])::uuid,'org.manage')));
drop policy if exists organization_assets_update on storage.objects;
create policy organization_assets_update on storage.objects for update to authenticated using(bucket_id='organization-assets' and (storage.foldername(name))[1] is not null and (core.has_org_permission(((storage.foldername(name))[1])::uuid,'documents.settings.manage') or core.has_org_permission(((storage.foldername(name))[1])::uuid,'org.manage'))) with check(bucket_id='organization-assets' and (storage.foldername(name))[1] is not null and (core.has_org_permission(((storage.foldername(name))[1])::uuid,'documents.settings.manage') or core.has_org_permission(((storage.foldername(name))[1])::uuid,'org.manage')));
drop policy if exists organization_assets_delete on storage.objects;
create policy organization_assets_delete on storage.objects for delete to authenticated using(bucket_id='organization-assets' and (storage.foldername(name))[1] is not null and (core.has_org_permission(((storage.foldername(name))[1])::uuid,'documents.settings.manage') or core.has_org_permission(((storage.foldername(name))[1])::uuid,'org.manage')));
