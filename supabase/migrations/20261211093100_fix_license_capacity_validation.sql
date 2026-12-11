-- Correct boolean state after aggregate queries and validate activated contract capacity.
create or replace function core.register_organization_device(
  p_organization_id uuid,
  p_device_key_hash text,
  p_device_label text,
  p_platform text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := auth.uid();
  v_sub core.organization_subscriptions%rowtype;
  v_plan core.saas_plan_catalog%rowtype;
  v_existing core.organization_registered_devices%rowtype;
  v_existing_found boolean := false;
  v_count integer;
  v_limit integer;
  v_device core.organization_registered_devices%rowtype;
begin
  if v_uid is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000'; end if;
  if not core.has_org_permission(p_organization_id,'org.manage') then
    raise exception 'PERMISSION_DENIED' using errcode='42501';
  end if;
  if p_device_key_hash !~ '^[a-f0-9]{64}$' then raise exception 'INVALID_DEVICE_KEY_HASH' using errcode='22023'; end if;
  if nullif(btrim(p_device_label),'') is null or length(p_device_label)>120 then raise exception 'INVALID_DEVICE_LABEL' using errcode='22023'; end if;
  if p_platform not in ('web','windows','macos','linux','android','ios','other') then raise exception 'INVALID_DEVICE_PLATFORM' using errcode='22023'; end if;

  select s.* into v_sub from core.organization_subscriptions s
   where s.organization_id=p_organization_id and s.subscription_status in ('trial','active')
     and (s.starts_at is null or s.starts_at<=now()) and (s.ends_at is null or s.ends_at>now())
   order by s.created_at desc limit 1;
  if not found then raise exception 'ACTIVE_SUBSCRIPTION_REQUIRED' using errcode='55000'; end if;

  select p.* into v_plan from core.saas_plan_catalog p
   where p.plan_code=v_sub.plan_code and p.commercial_status='active';
  if not found then raise exception 'ACTIVE_PLAN_NOT_AVAILABLE' using errcode='55000'; end if;

  select d.* into v_existing from core.organization_registered_devices d
   where d.organization_id=p_organization_id and d.device_key_hash=p_device_key_hash;
  v_existing_found := found;
  if v_existing_found and v_existing.device_status='active' then
    update core.organization_registered_devices
       set device_label=btrim(p_device_label),platform=p_platform,last_seen_at=now()
     where id=v_existing.id returning * into v_device;
    return jsonb_build_object('status','already_registered','device_id',v_device.id);
  end if;

  select count(*) into v_count from core.organization_registered_devices d
   where d.organization_id=p_organization_id and d.device_status='active';
  v_limit := case when v_plan.max_devices is null then null else v_plan.max_devices+v_sub.extra_devices end;
  if v_limit is not null and v_count+1>v_limit then
    raise exception 'LICENSE_DEVICE_LIMIT_REACHED: limite de dispositivos do plano atingido' using errcode='23514';
  end if;

  if v_existing_found then
    update core.organization_registered_devices
       set device_label=btrim(p_device_label),platform=p_platform,device_status='active',
           last_seen_at=now(),registered_by=v_uid,revoked_at=null,revoked_by=null
     where id=v_existing.id returning * into v_device;
  else
    insert into core.organization_registered_devices
      (organization_id,device_key_hash,device_label,platform,registered_by)
    values (p_organization_id,p_device_key_hash,btrim(p_device_label),p_platform,v_uid)
    returning * into v_device;
  end if;
  return jsonb_build_object('status','registered','device_id',v_device.id);
end;
$function$;

create or replace function core.get_organization_license_overview(p_organization_id uuid)
returns jsonb
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_sub core.organization_subscriptions%rowtype;
  v_plan core.saas_plan_catalog%rowtype;
  v_has_sub boolean := false;
  v_users integer;
  v_facilities integer;
  v_devices integer;
  v_modules text[];
begin
  if auth.uid() is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000'; end if;
  if not core.has_org_permission(p_organization_id,'org.manage') then raise exception 'PERMISSION_DENIED' using errcode='42501'; end if;

  select s.* into v_sub from core.organization_subscriptions s
   where s.organization_id=p_organization_id and s.subscription_status in ('trial','active')
     and (s.starts_at is null or s.starts_at<=now()) and (s.ends_at is null or s.ends_at>now())
   order by s.created_at desc limit 1;
  v_has_sub := found;

  select count(*) into v_users from core.organization_memberships
   where organization_id=p_organization_id and membership_status='active';
  select count(*) into v_facilities from core.facilities
   where organization_id=p_organization_id and status='active';
  select count(*) into v_devices from core.organization_registered_devices
   where organization_id=p_organization_id and device_status='active';

  if not v_has_sub then
    return jsonb_build_object('subscription_status','pending_contract',
      'active_users',v_users,'active_facilities',v_facilities,'active_devices',v_devices,
      'message','A instituição ainda não possui subscrição activada.');
  end if;

  select p.* into v_plan from core.saas_plan_catalog p where p.plan_code=v_sub.plan_code;
  select coalesce(array_agg(distinct x.module_code), '{}') into v_modules
    from (
      select unnest(v_plan.included_modules) as module_code
      union
      select unnest(v_sub.add_on_modules) as module_code
    ) x;

  return jsonb_build_object(
    'subscription_id',v_sub.id,'plan_code',v_sub.plan_code,'plan_name',v_plan.display_name,
    'subscription_status',v_sub.subscription_status,'starts_at',v_sub.starts_at,'ends_at',v_sub.ends_at,
    'active_users',v_users,'user_limit',case when v_plan.max_users is null then null else v_plan.max_users+v_sub.extra_users end,
    'active_facilities',v_facilities,'facility_limit',case when v_plan.max_facilities is null then null else v_plan.max_facilities+v_sub.extra_facilities end,
    'active_devices',v_devices,'device_limit',case when v_plan.max_devices is null then null else v_plan.max_devices+v_sub.extra_devices end,
    'modules',to_jsonb(v_modules),'add_on_modules',to_jsonb(v_sub.add_on_modules),
    'backup_frequency_hours',v_plan.backup_frequency_hours,'backup_retention_days',v_plan.backup_retention_days,
    'support_level',v_plan.support_level,'contract_reference',v_sub.contract_reference
  );
end;
$function$;

create or replace function core.validate_subscription_capacity()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_plan core.saas_plan_catalog%rowtype;
  v_users integer;
  v_facilities integer;
  v_user_limit integer;
  v_facility_limit integer;
begin
  if new.subscription_status not in ('trial','active') then return new; end if;
  if new.starts_at is not null and new.starts_at>now() then return new; end if;
  if new.ends_at is not null and new.ends_at<=now() then return new; end if;

  select p.* into v_plan from core.saas_plan_catalog p
   where p.plan_code=new.plan_code and p.commercial_status='active';
  if not found then raise exception 'ACTIVE_PLAN_NOT_AVAILABLE' using errcode='55000'; end if;

  select count(*) into v_users from core.organization_memberships
   where organization_id=new.organization_id and membership_status='active';
  select count(*) into v_facilities from core.facilities
   where organization_id=new.organization_id and status='active';
  v_user_limit := case when v_plan.max_users is null then null else v_plan.max_users+new.extra_users end;
  v_facility_limit := case when v_plan.max_facilities is null then null else v_plan.max_facilities+new.extra_facilities end;

  if v_user_limit is not null and v_users>v_user_limit then
    raise exception 'LICENSE_USER_LIMIT_BELOW_CURRENT_USAGE' using errcode='23514';
  end if;
  if v_facility_limit is not null and v_facilities>v_facility_limit then
    raise exception 'LICENSE_FACILITY_LIMIT_BELOW_CURRENT_USAGE' using errcode='23514';
  end if;
  return new;
end;
$function$;

drop trigger if exists validate_subscription_capacity on core.organization_subscriptions;
create trigger validate_subscription_capacity
before insert or update of plan_code,subscription_status,starts_at,ends_at,extra_users,extra_facilities
on core.organization_subscriptions
for each row execute function core.validate_subscription_capacity();

revoke all on function core.validate_subscription_capacity() from public,anon,authenticated;
