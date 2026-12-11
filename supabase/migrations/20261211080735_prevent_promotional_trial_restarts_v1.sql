-- Prevent promotional 15-day trial restarts on the same subscription.
-- A promotion is one-time per subscription; the clock cannot be reset by reapplying it.

CREATE OR REPLACE FUNCTION core.api_platform_admin_start_promotional_trial(
  p_subscription_id uuid,
  p_promotion_code text DEFAULT 'PROMO-15-DIAS'::text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
declare
  v_role text;
  v_before jsonb;
  v_after jsonb;
  v_org uuid;
  v_start timestamptz;
  v_end timestamptz;
begin
  if auth.uid() is null then
    raise exception 'AUTHENTICATION_REQUIRED' using errcode='28000';
  end if;

  select a.admin_role into v_role
    from core.platform_administrators a
   where a.user_id=auth.uid() and a.admin_status='active';

  if v_role is null then
    raise exception 'PLATFORM_ADMIN_REQUIRED' using errcode='42501';
  end if;
  if v_role not in ('platform_owner','platform_operations','platform_finance') then
    raise exception 'PLATFORM_ADMIN_READ_ONLY' using errcode='42501';
  end if;
  if nullif(btrim(p_promotion_code),'') is null then
    raise exception 'PROMOTION_CODE_REQUIRED' using errcode='22023';
  end if;

  select to_jsonb(s),s.organization_id
    into v_before,v_org
    from core.organization_subscriptions s
   where s.id=p_subscription_id
   for update;

  if v_org is null then
    raise exception 'SUBSCRIPTION_NOT_FOUND' using errcode='P0002';
  end if;

  -- A promotional trial is one-time per subscription; never reset its clock.
  if coalesce((v_before->>'is_promotional')::boolean,false)
     or nullif(v_before->>'trial_started_at','') is not null
     or nullif(v_before->>'promotion_code','') is not null then
    raise exception 'PROMOTION_ALREADY_USED' using errcode='23514';
  end if;

  v_start:=now();
  v_end:=v_start+interval '15 days';

  update core.organization_subscriptions s set
    subscription_status='trial',
    starts_at=v_start,
    ends_at=v_end,
    is_promotional=true,
    promotion_code=left(btrim(p_promotion_code),80),
    trial_started_at=v_start,
    trial_ends_at=v_end,
    billing_starts_at=v_end,
    notes=concat_ws(E'\\n',nullif(s.notes,''),'Adesão promocional: 15 dias gratuitos. Cobrança prevista a partir de '||to_char(v_end at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"')||'.'),
    updated_by=auth.uid(),
    updated_at=now()
  where s.id=p_subscription_id
  returning to_jsonb(s.*) into v_after;

  insert into audit.platform_admin_events(
    actor_user_id,organization_id,subscription_id,action_code,before_state,after_state,note
  ) values (
    auth.uid(),v_org,p_subscription_id,
    'subscription.promotion_15_days_started',v_before,v_after,
    'Período promocional de 15 dias iniciado. A cobrança só poderá começar após o fim do período e aceitação das condições comerciais.'
  );

  return jsonb_build_object(
    'status','promotional_trial_started',
    'subscription_id',p_subscription_id,
    'trial_started_at',v_start,
    'trial_ends_at',v_end,
    'billing_starts_at',v_end,
    'free_days',15
  );
end;
$function$;
