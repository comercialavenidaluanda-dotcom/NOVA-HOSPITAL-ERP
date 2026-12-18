-- OT-023 — Comunicação Institucional
-- Tabelas isoladas por organização; mensagens individuais e comunicados.
create schema if not exists communications;
grant usage on schema communications to authenticated;
revoke all on schema communications from anon, public;

create table if not exists communications.announcements (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null references core.organizations(id) on delete cascade,
 title text not null check (char_length(btrim(title)) between 3 and 180),
 body text not null check (char_length(btrim(body)) between 1 and 12000),
 priority text not null default 'normal' check (priority in ('normal','important','urgent')),
 status text not null default 'draft' check (status in ('draft','published','archived')),
 published_at timestamptz,
 expires_at timestamptz,
 created_by uuid not null references auth.users(id),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 check (expires_at is null or published_at is null or expires_at > published_at)
);
create index if not exists announcements_org_status_published_idx
 on communications.announcements (organization_id,status,published_at desc);
alter table communications.announcements enable row level security;
alter table communications.announcements force row level security;

create table if not exists communications.announcement_reads (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null references core.organizations(id) on delete cascade,
 announcement_id uuid not null references communications.announcements(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 read_at timestamptz not null default now(),
 unique (announcement_id,user_id)
);
create index if not exists announcement_reads_user_idx
 on communications.announcement_reads (organization_id,user_id,read_at desc);
alter table communications.announcement_reads enable row level security;
alter table communications.announcement_reads force row level security;

create table if not exists communications.messages (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null references core.organizations(id) on delete cascade,
 sender_user_id uuid not null references auth.users(id),
 recipient_user_id uuid not null references auth.users(id),
 subject text not null check (char_length(btrim(subject)) between 2 and 160),
 body text not null check (char_length(btrim(body)) between 1 and 8000),
 created_at timestamptz not null default now(),
 read_at timestamptz,
 check (sender_user_id <> recipient_user_id)
);
create index if not exists communications_messages_inbox_idx
 on communications.messages (organization_id,recipient_user_id,created_at desc);
create index if not exists communications_messages_sent_idx
 on communications.messages (organization_id,sender_user_id,created_at desc);
alter table communications.messages enable row level security;
alter table communications.messages force row level security;

insert into core.permissions(permission_code,description,domain)
values
 ('communications.read','Consultar comunicados e mensagens próprias.','communications'),
 ('communications.send','Enviar mensagens internas a membros activos.','communications'),
 ('communications.announce','Criar e publicar comunicados institucionais.','communications')
on conflict (permission_code) do update
 set description=excluded.description,domain=excluded.domain;

-- Todos os perfis activos podem ler comunicados e enviar mensagens individuais.
insert into core.role_permissions(role_id,permission_id)
select r.id,p.id
from core.roles r
cross join core.permissions p
where r.status='active'
 and p.permission_code in ('communications.read','communications.send')
on conflict do nothing;

-- Apenas os perfis de administração institucional podem publicar comunicados gerais.
insert into core.role_permissions(role_id,permission_id)
select r.id,p.id
from core.roles r
cross join core.permissions p
where r.status='active'
 and r.role_key in ('group_owner','hospital_admin','institution_admin')
 and p.permission_code='communications.announce'
on conflict do nothing;

revoke all on communications.announcements, communications.announcement_reads, communications.messages from anon, public;
grant select,insert on communications.announcements to authenticated;
grant select,insert on communications.announcement_reads to authenticated;
grant select,insert on communications.messages to authenticated;
revoke update on communications.messages from anon,authenticated;
grant update(read_at) on communications.messages to authenticated;

create policy announcements_select_member on communications.announcements
 for select to authenticated
 using (
  core.is_org_member(organization_id)
  and core.has_org_permission(organization_id,'communications.read')
  and (
   (status='published' and (published_at is null or published_at <= now()) and (expires_at is null or expires_at > now()))
   or core.has_org_permission(organization_id,'communications.announce')
  )
);
create policy announcements_insert_manager on communications.announcements
 for insert to authenticated
 with check (
  created_by=(select auth.uid())
  and core.has_org_permission(organization_id,'communications.announce')
);

create policy announcement_reads_select_self on communications.announcement_reads
 for select to authenticated
 using (user_id=(select auth.uid()) and core.is_org_member(organization_id)
 and core.has_org_permission(organization_id,'communications.read'));
create policy announcement_reads_insert_self on communications.announcement_reads
 for insert to authenticated
 with check (
  user_id=(select auth.uid())
  and core.is_org_member(organization_id)
  and exists (
   select 1 from communications.announcements a
   where a.id=announcement_reads.announcement_id
    and a.organization_id=announcement_reads.organization_id
    and a.status='published'
    and (a.published_at is null or a.published_at <= now())
    and (a.expires_at is null or a.expires_at > now())
  )
 );

create policy messages_select_participant on communications.messages
 for select to authenticated
 using (
  core.is_org_member(organization_id)
  and core.has_org_permission(organization_id,'communications.read')
  and ((sender_user_id=(select auth.uid())) or (recipient_user_id=(select auth.uid())))
);
create policy messages_insert_sender on communications.messages
 for insert to authenticated
 with check (
  sender_user_id=(select auth.uid())
  and core.is_org_member(organization_id)
  and core.has_org_permission(organization_id,'communications.send')
  and exists (
   select 1 from core.organization_memberships m
   join core.user_profiles p on p.user_id=m.user_id and p.status='active'
   where m.organization_id=messages.organization_id
    and m.user_id=messages.recipient_user_id
    and m.membership_status='active'
  )
);
create policy messages_update_recipient_read on communications.messages
 for update to authenticated
 using (recipient_user_id=(select auth.uid()) and core.is_org_member(organization_id))
 with check (recipient_user_id=(select auth.uid()) and core.is_org_member(organization_id));

-- Directory RPC: exposes only active member IDs and display names to authorised
-- senders. It deliberately avoids granting broad SELECT on core.user_profiles.
create or replace function communications.list_directory(p_organization_id uuid)
returns table(user_id uuid, display_name text)
language sql
stable
security definer
set search_path = ''
as $function$
 select
  m.user_id,
  coalesce(nullif(btrim(p.preferred_name),''),nullif(btrim(p.full_name),''),'Utilizador')::text
 from core.organization_memberships m
 join core.user_profiles p on p.user_id=m.user_id and p.status='active'
 where m.organization_id=p_organization_id
  and m.membership_status='active'
  and m.user_id <> (select auth.uid())
  and (select auth.uid()) is not null
  and core.is_org_member(p_organization_id)
  and core.has_org_permission(p_organization_id,'communications.send');
$function$;

revoke all on function communications.list_directory(uuid) from public,anon;
grant execute on function communications.list_directory(uuid) to authenticated;
comment on function communications.list_directory(uuid) is
 'Returns only active member IDs and display names to authenticated communication senders within their own organization.';
