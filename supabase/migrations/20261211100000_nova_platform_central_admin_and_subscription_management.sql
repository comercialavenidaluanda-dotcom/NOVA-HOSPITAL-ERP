create table if not exists core.platform_administrators (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null unique references auth.users(id) on delete restrict,
 admin_role text not null check (admin_role in ('platform_owner','platform_operations','platform_finance','platform_support')),
 admin_status text not null default 'active' check (admin_status in ('active','suspended')),
 created_by uuid references auth.users(id) on delete set null,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table if not exists audit.platform_admin_events (
 id uuid primary key default gen_random_uuid(),
 actor_user_id uuid not null references auth.users(id) on delete restrict,
 organization_id uuid references core.organizations(id) on delete restrict,
 subscription_id uuid references core.organization_subscriptions(id) on delete set null,
 action_code text not null,
 before_state jsonb,
 after_state jsonb,
 note text,
 created_at timestamptz not null default now()
);
create index if not exists platform_admin_events_org_created_idx on audit.platform_admin_events(organization_id,created_at desc);
create index if not exists platform_admin_events_actor_created_idx on audit.platform_admin_events(actor_user_id,created_at desc);
alter table core.platform_administrators enable row level security;
alter table core.platform_administrators force row level security;
alter table audit.platform_admin_events enable row level security;
alter table audit.platform_admin_events force row level security;
revoke all on core.platform_administrators from anon,authenticated;
revoke all on audit.platform_admin_events from anon,authenticated;
grant all on core.platform_administrators to service_role;
grant all on audit.platform_admin_events to service_role;

create or replace function core.is_platform_administrator()
returns boolean language sql stable security definer set search_path=''
as $$
 select exists(select 1 from core.platform_administrators a where a.user_id=auth.uid() and a.admin_status='active');
$$;
revoke all on function core.is_platform_administrator() from public,anon;
grant execute on function core.is_platform_administrator() to authenticated;

create or replace function core.api_platform_admin_overview()
returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare v_role text; v_result jsonb;
begin
 if auth.uid() is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000'; end if;
 select a.admin_role into v_role from core.platform_administrators a where a.user_id=auth.uid() and a.admin_status='active';
 if v_role is null then raise exception 'PLATFORM_ADMIN_REQUIRED' using errcode='42501'; end if;
 select jsonb_build_object(
  'admin_role',v_role,
  'organizations',coalesce((select jsonb_agg(jsonb_build_object(
   'organization_id',o.id,'legal_name',o.legal_name,'display_name',o.display_name,'slug',o.slug,
   'country_code',o.country_code,'status',o.status,'created_at',o.created_at,
   'subscription_id',s.id,'plan_code',s.plan_code,'subscription_status',coalesce(s.subscription_status,'pending_contract'),
   'starts_at',s.starts_at,'ends_at',s.ends_at,'contract_reference',s.contract_reference,'billing_period',s.billing_period,
   'extra_users',coalesce(s.extra_users,0),'extra_facilities',coalesce(s.extra_facilities,0),'extra_devices',coalesce(s.extra_devices,0),
   'add_on_modules',coalesce(to_jsonb(s.add_on_modules),'[]'::jsonb),
   'active_users',(select count(*) from core.organization_memberships m where m.organization_id=o.id and m.membership_status='active'),
   'active_facilities',(select count(*) from core.facilities f where f.organization_id=o.id and f.status='active'),
   'active_devices',(select count(*) from core.organization_registered_devices d where d.organization_id=o.id and d.device_status='active')
  ) order by o.created_at desc) from core.organizations o left join lateral (
   select x.* from core.organization_subscriptions x where x.organization_id=o.id order by x.created_at desc limit 1
  ) s on true),'[]'::jsonb),
  'plans',coalesce((select jsonb_agg(jsonb_build_object('plan_code',p.plan_code,'display_name',p.display_name,'price_amount',p.price_amount,'currency_code',p.currency_code,'billing_period',p.billing_period,'max_users',p.max_users,'max_facilities',p.max_facilities,'max_devices',p.max_devices,'included_modules',p.included_modules) order by p.sort_order) from core.saas_plan_catalog p where p.commercial_status='active'),'[]'::jsonb),
  'modules',coalesce((select jsonb_agg(jsonb_build_object('module_code',m.module_code,'display_name',m.display_name,'price_amount',m.price_amount,'currency_code',m.currency_code,'billing_period',m.billing_period) order by m.sort_order) from core.saas_module_catalog m where m.is_active),'[]'::jsonb),
  'recent_events',coalesce((select jsonb_agg(jsonb_build_object('action_code',e.action_code,'organization_id',e.organization_id,'subscription_id',e.subscription_id,'note',e.note,'created_at',e.created_at,'actor_user_id',e.actor_user_id) order by e.created_at desc) from (select * from audit.platform_admin_events order by created_at desc limit 50) e),'[]'::jsonb)
 ) into v_result;
 return v_result;
end;
$$;
revoke all on function core.api_platform_admin_overview() from public,anon;
grant execute on function core.api_platform_admin_overview() to authenticated;

create or replace function core.api_platform_admin_save_subscription(
 p_organization_id uuid,p_plan_code text,p_subscription_status text,p_starts_at timestamptz,p_ends_at timestamptz,
 p_extra_users integer,p_extra_facilities integer,p_extra_devices integer,p_extra_concurrent_sessions integer,
 p_add_on_modules text[],p_contract_reference text,p_billing_period text,p_notes text
)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_admin_role text; v_plan core.saas_plan_catalog%rowtype; v_subscription_id uuid; v_before jsonb; v_after jsonb; v_modules text[];
begin
 if auth.uid() is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000'; end if;
 select a.admin_role into v_admin_role from core.platform_administrators a where a.user_id=auth.uid() and a.admin_status='active';
 if v_admin_role is null then raise exception 'PLATFORM_ADMIN_REQUIRED' using errcode='42501'; end if;
 if v_admin_role not in ('platform_owner','platform_operations','platform_finance') then raise exception 'PLATFORM_ADMIN_READ_ONLY' using errcode='42501'; end if;
 if not exists(select 1 from core.organizations o where o.id=p_organization_id) then raise exception 'ORGANIZATION_NOT_FOUND' using errcode='P0002'; end if;
 if p_subscription_status not in ('pending_contract','trial','active','suspended','expired','cancelled') then raise exception 'INVALID_SUBSCRIPTION_STATUS' using errcode='22023'; end if;
 if p_billing_period not in ('monthly','quarterly','semiannual','annual','contract') then raise exception 'INVALID_BILLING_PERIOD' using errcode='22023'; end if;
 if coalesce(p_extra_users,-1)<0 or coalesce(p_extra_facilities,-1)<0 or coalesce(p_extra_devices,-1)<0 or coalesce(p_extra_concurrent_sessions,-1)<0 then raise exception 'INVALID_EXTRA_CAPACITY' using errcode='22023'; end if;
 if p_starts_at is not null and p_ends_at is not null and p_ends_at<=p_starts_at then raise exception 'INVALID_CONTRACT_DATES' using errcode='22023'; end if;
 select * into v_plan from core.saas_plan_catalog p where p.plan_code=p_plan_code and p.commercial_status='active';
 if not found then raise exception 'ACTIVE_PLAN_NOT_FOUND' using errcode='22023'; end if;
 select coalesce(array_agg(distinct x),'{}') into v_modules from unnest(coalesce(p_add_on_modules,'{}')) x;
 if exists(select 1 from unnest(v_modules) x where not exists(select 1 from core.saas_module_catalog m where m.module_code=x and m.is_active)) then raise exception 'INVALID_ADD_ON_MODULE' using errcode='22023'; end if;
 select s.id,to_jsonb(s) into v_subscription_id,v_before from core.organization_subscriptions s where s.organization_id=p_organization_id order by s.created_at desc limit 1 for update;
 if v_subscription_id is null then
  insert into core.organization_subscriptions(organization_id,plan_code,subscription_status,starts_at,ends_at,extra_users,extra_facilities,extra_devices,extra_concurrent_sessions,add_on_modules,contract_reference,billing_period,notes,created_by,updated_by)
  values(p_organization_id,p_plan_code,p_subscription_status,p_starts_at,p_ends_at,p_extra_users,p_extra_facilities,p_extra_devices,p_extra_concurrent_sessions,v_modules,nullif(btrim(p_contract_reference),''),p_billing_period,nullif(btrim(p_notes),''),auth.uid(),auth.uid())
  returning id,to_jsonb(core.organization_subscriptions.*) into v_subscription_id,v_after;
 else
  update core.organization_subscriptions s set plan_code=p_plan_code,subscription_status=p_subscription_status,starts_at=p_starts_at,ends_at=p_ends_at,extra_users=p_extra_users,extra_facilities=p_extra_facilities,extra_devices=p_extra_devices,extra_concurrent_sessions=p_extra_concurrent_sessions,add_on_modules=v_modules,contract_reference=nullif(btrim(p_contract_reference),''),billing_period=p_billing_period,notes=nullif(btrim(p_notes),''),updated_by=auth.uid(),updated_at=now()
  where s.id=v_subscription_id returning to_jsonb(s.*) into v_after;
 end if;
 insert into audit.platform_admin_events(actor_user_id,organization_id,subscription_id,action_code,before_state,after_state,note)
 values(auth.uid(),p_organization_id,v_subscription_id,case when v_before is null then 'subscription.created' else 'subscription.updated' end,v_before,v_after,nullif(btrim(p_notes),''));
 return jsonb_build_object('status','saved','subscription_id',v_subscription_id,'subscription_status',p_subscription_status);
end;
$$;
revoke all on function core.api_platform_admin_save_subscription(uuid,text,text,timestamptz,timestamptz,integer,integer,integer,integer,text[],text,text,text) from public,anon;
grant execute on function core.api_platform_admin_save_subscription(uuid,text,text,timestamptz,timestamptz,integer,integer,integer,integer,text[],text,text,text) to authenticated;