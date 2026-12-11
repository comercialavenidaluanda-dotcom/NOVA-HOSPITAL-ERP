-- NOVA HOSPITAL ERP | Cash and bank management
-- Applied to the designated Supabase project.
-- Adds tenant-scoped bank accounts, cash registers, sessions, movements and internal transfers.
-- Preview RPCs are read-only; no automatic cash close or bank settlement.

create table if not exists accounting.bank_accounts (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null references core.organizations(id) on delete restrict,
 account_name text not null, bank_name text not null,
 account_number_masked text not null, iban text,
 currency_code text not null default 'AOA',
 opening_balance numeric(18,2) not null default 0 check(opening_balance>=0),
 opening_balance_date date not null default current_date,
 ledger_account_id uuid,
 active boolean not null default true,
 created_by uuid not null references auth.users(id),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(organization_id,id), unique(organization_id,account_name),
 foreign key(organization_id,ledger_account_id) references accounting.accounts(organization_id,id)
);

create table if not exists accounting.cash_registers (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null references core.organizations(id) on delete restrict,
 facility_id uuid, register_code text not null, register_name text not null,
 currency_code text not null default 'AOA', active boolean not null default true,
 created_by uuid not null references auth.users(id), created_at timestamptz not null default now(),
 unique(organization_id,id), unique(organization_id,register_code)
);

create table if not exists accounting.cash_sessions (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null references core.organizations(id) on delete restrict,
 cash_register_id uuid not null, opened_by uuid not null references auth.users(id),
 opened_at timestamptz not null default now(), opening_amount numeric(18,2) not null default 0 check(opening_amount>=0),
 closed_by uuid references auth.users(id), closed_at timestamptz,
 counted_closing_amount numeric(18,2), expected_closing_amount numeric(18,2), variance_amount numeric(18,2),
 status text not null default 'open' check(status in ('open','closed','reviewed')),
 notes text, created_at timestamptz not null default now(),
 unique(organization_id,id),
 foreign key(organization_id,cash_register_id) references accounting.cash_registers(organization_id,id),
 check((status='open' and closed_at is null and closed_by is null)
   or (status in ('closed','reviewed') and closed_at is not null and closed_by is not null
   and counted_closing_amount is not null and expected_closing_amount is not null))
);
create unique index if not exists cash_sessions_one_open_per_register
 on accounting.cash_sessions(organization_id,cash_register_id) where status='open';

create table if not exists accounting.cash_movements (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null references core.organizations(id) on delete restrict,
 cash_session_id uuid not null,
 movement_type text not null check(movement_type in ('receipt','refund','expense','cash_in','cash_out','deposit_to_bank','withdrawal_from_bank')),
 direction text not null check(direction in ('in','out')),
 amount numeric(18,2) not null check(amount>0), currency_code text not null default 'AOA',
 movement_date timestamptz not null default now(), reference text, description text not null,
 source_type text, source_id uuid, recorded_by uuid not null references auth.users(id),
 created_at timestamptz not null default now(),
 foreign key(organization_id,cash_session_id) references accounting.cash_sessions(organization_id,id)
);

create table if not exists accounting.bank_transfers (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null references core.organizations(id) on delete restrict,
 source_bank_account_id uuid not null, destination_bank_account_id uuid not null,
 transfer_date date not null, amount numeric(18,2) not null check(amount>0),
 currency_code text not null, reference text, description text not null,
 status text not null default 'draft' check(status in ('draft','submitted','approved','executed','cancelled')),
 created_by uuid not null references auth.users(id), approved_by uuid references auth.users(id),
 approved_at timestamptz, executed_by uuid references auth.users(id), executed_at timestamptz,
 created_at timestamptz not null default now(),
 foreign key(organization_id,source_bank_account_id) references accounting.bank_accounts(organization_id,id),
 foreign key(organization_id,destination_bank_account_id) references accounting.bank_accounts(organization_id,id),
 check(source_bank_account_id<>destination_bank_account_id),
 check((status not in ('approved','executed') or (approved_by is not null and approved_at is not null))
   and (status<>'executed' or (executed_by is not null and executed_at is not null)))
);

create index if not exists bank_accounts_org_active_idx on accounting.bank_accounts(organization_id,active);
create index if not exists cash_registers_org_active_idx on accounting.cash_registers(organization_id,active);
create index if not exists cash_movements_session_date_idx on accounting.cash_movements(organization_id,cash_session_id,movement_date);
create index if not exists bank_transfers_org_date_idx on accounting.bank_transfers(organization_id,transfer_date,status);

alter table accounting.bank_accounts enable row level security;
alter table accounting.bank_accounts force row level security;
alter table accounting.cash_registers enable row level security;
alter table accounting.cash_registers force row level security;
alter table accounting.cash_sessions enable row level security;
alter table accounting.cash_sessions force row level security;
alter table accounting.cash_movements enable row level security;
alter table accounting.cash_movements force row level security;
alter table accounting.bank_transfers enable row level security;
alter table accounting.bank_transfers force row level security;

create policy bank_accounts_read on accounting.bank_accounts for select to authenticated
 using(core.is_org_member(organization_id) and (core.has_org_permission(organization_id,'finance.read') or core.has_org_permission(organization_id,'finance.manage') or core.has_org_permission(organization_id,'accounting.read') or core.has_org_permission(organization_id,'accounting.manage')));
create policy bank_accounts_manage on accounting.bank_accounts for all to authenticated
 using(core.is_org_member(organization_id) and core.has_org_permission(organization_id,'finance.manage'))
 with check(core.is_org_member(organization_id) and core.has_org_permission(organization_id,'finance.manage'));

create policy cash_registers_read on accounting.cash_registers for select to authenticated
 using(core.is_org_member(organization_id) and (core.has_org_permission(organization_id,'finance.read') or core.has_org_permission(organization_id,'finance.manage')));
create policy cash_registers_manage on accounting.cash_registers for all to authenticated
 using(core.is_org_member(organization_id) and core.has_org_permission(organization_id,'finance.manage'))
 with check(core.is_org_member(organization_id) and core.has_org_permission(organization_id,'finance.manage'));

create policy cash_sessions_read on accounting.cash_sessions for select to authenticated
 using(core.is_org_member(organization_id) and (core.has_org_permission(organization_id,'finance.read') or core.has_org_permission(organization_id,'finance.manage')));
create policy cash_sessions_manage on accounting.cash_sessions for all to authenticated
 using(core.is_org_member(organization_id) and core.has_org_permission(organization_id,'finance.manage'))
 with check(core.is_org_member(organization_id) and core.has_org_permission(organization_id,'finance.manage'));

create policy cash_movements_read on accounting.cash_movements for select to authenticated
 using(core.is_org_member(organization_id) and (core.has_org_permission(organization_id,'finance.read') or core.has_org_permission(organization_id,'finance.manage')));
create policy cash_movements_insert on accounting.cash_movements for insert to authenticated
 with check(core.is_org_member(organization_id) and core.has_org_permission(organization_id,'finance.manage')
 and recorded_by=auth.uid() and exists(select 1 from accounting.cash_sessions s
 where s.organization_id=cash_movements.organization_id and s.id=cash_movements.cash_session_id and s.status='open'));

create policy bank_transfers_read on accounting.bank_transfers for select to authenticated
 using(core.is_org_member(organization_id) and (core.has_org_permission(organization_id,'finance.read') or core.has_org_permission(organization_id,'finance.manage')));
create policy bank_transfers_manage on accounting.bank_transfers for all to authenticated
 using(core.is_org_member(organization_id) and core.has_org_permission(organization_id,'finance.manage'))
 with check(core.is_org_member(organization_id) and core.has_org_permission(organization_id,'finance.manage'));

grant select,insert,update,delete on accounting.bank_accounts,accounting.cash_registers,accounting.cash_sessions,accounting.bank_transfers to authenticated;
grant select,insert on accounting.cash_movements to authenticated;

create or replace function accounting.cash_session_close_preview_internal(p_organization_id uuid,p_cash_session_id uuid,p_counted_closing_amount numeric)
returns jsonb language plpgsql security invoker set search_path=''
as $function$
declare v_session accounting.cash_sessions%rowtype; v_in numeric(18,2); v_out numeric(18,2); v_expected numeric(18,2);
begin
 if auth.uid() is null or not core.is_org_member(p_organization_id) or not core.has_org_permission(p_organization_id,'finance.manage') then
  raise exception 'CASH_SESSION_ACCESS_REQUIRED' using errcode='42501'; end if;
 if p_counted_closing_amount is null or p_counted_closing_amount<0 then raise exception 'INVALID_CASH_COUNT' using errcode='22023'; end if;
 select * into v_session from accounting.cash_sessions s where s.organization_id=p_organization_id and s.id=p_cash_session_id for update;
 if not found then raise exception 'CASH_SESSION_NOT_FOUND'; end if;
 if v_session.status<>'open' then raise exception 'CASH_SESSION_NOT_OPEN'; end if;
 select coalesce(sum(m.amount) filter(where m.direction='in'),0),coalesce(sum(m.amount) filter(where m.direction='out'),0)
 into v_in,v_out from accounting.cash_movements m where m.organization_id=p_organization_id and m.cash_session_id=p_cash_session_id;
 v_expected:=v_session.opening_amount+v_in-v_out;
 return jsonb_build_object('cash_session_id',p_cash_session_id,'opening_amount',v_session.opening_amount,
 'total_in',v_in,'total_out',v_out,'expected_closing_amount',v_expected,
 'counted_closing_amount',p_counted_closing_amount,'variance_amount',p_counted_closing_amount-v_expected,
 'ready_to_close',true,'closed_automatically',false,'generated_at',now());
end; $function$;
revoke all on function accounting.cash_session_close_preview_internal(uuid,uuid,numeric) from public;
grant execute on function accounting.cash_session_close_preview_internal(uuid,uuid,numeric) to authenticated;

create or replace function accounting.cash_bank_workspace_internal(p_organization_id uuid,p_start_date date,p_end_date date)
returns jsonb language plpgsql security invoker set search_path=''
as $function$
declare v_cash jsonb; v_banks jsonb; v_transfers jsonb;
begin
 if auth.uid() is null or not core.is_org_member(p_organization_id) or not (core.has_org_permission(p_organization_id,'finance.read') or core.has_org_permission(p_organization_id,'finance.manage')) then
  raise exception 'CASH_BANK_ACCESS_REQUIRED' using errcode='42501'; end if;
 if p_start_date is null or p_end_date is null or p_start_date>p_end_date or p_end_date-p_start_date>366 then
  raise exception 'INVALID_CASH_BANK_DATE_RANGE' using errcode='22023'; end if;
 select coalesce(jsonb_agg(jsonb_build_object('register_id',r.id,'register_code',r.register_code,'register_name',r.register_name,
 'currency_code',r.currency_code,'open_sessions',s.open_sessions,'sessions_in_period',s.sessions_in_period,
 'movement_in',s.movement_in,'movement_out',s.movement_out) order by r.register_code),'[]'::jsonb)
 into v_cash from accounting.cash_registers r
 left join lateral(select count(*) filter(where cs.status='open') open_sessions,count(*) sessions_in_period,
 coalesce(sum(cm.amount) filter(where cm.direction='in'),0) movement_in,coalesce(sum(cm.amount) filter(where cm.direction='out'),0) movement_out
 from accounting.cash_sessions cs left join accounting.cash_movements cm on cm.organization_id=cs.organization_id and cm.cash_session_id=cs.id
 and cm.movement_date::date between p_start_date and p_end_date
 where cs.organization_id=r.organization_id and cs.cash_register_id=r.id and cs.opened_at::date between p_start_date and p_end_date) s on true
 where r.organization_id=p_organization_id and r.active;
 select coalesce(jsonb_agg(jsonb_build_object('bank_account_id',b.id,'account_name',b.account_name,'bank_name',b.bank_name,
 'account_number_masked',b.account_number_masked,'currency_code',b.currency_code,'opening_balance',b.opening_balance,
 'opening_balance_date',b.opening_balance_date,'active',b.active) order by b.account_name),'[]'::jsonb)
 into v_banks from accounting.bank_accounts b where b.organization_id=p_organization_id;
 select jsonb_build_object('draft',count(*) filter(where t.status='draft'),'submitted',count(*) filter(where t.status='submitted'),
 'approved',count(*) filter(where t.status='approved'),'executed',count(*) filter(where t.status='executed'),
 'cancelled',count(*) filter(where t.status='cancelled'),'executed_amount',coalesce(sum(t.amount) filter(where t.status='executed'),0))
 into v_transfers from accounting.bank_transfers t where t.organization_id=p_organization_id and t.transfer_date between p_start_date and p_end_date;
 return jsonb_build_object('organization_id',p_organization_id,'period',jsonb_build_object('start_date',p_start_date,'end_date',p_end_date),
 'cash_registers',v_cash,'bank_accounts',v_banks,'bank_transfers',coalesce(v_transfers,'{}'::jsonb),'read_only',true,'generated_at',now());
end; $function$;
revoke all on function accounting.cash_bank_workspace_internal(uuid,date,date) from public;
grant execute on function accounting.cash_bank_workspace_internal(uuid,date,date) to authenticated;
