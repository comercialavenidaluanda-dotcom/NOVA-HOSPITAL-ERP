
create table patient.guardians (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null references core.organizations(id) on delete restrict,
 full_name text not null check (length(btrim(full_name)) between 2 and 200),
 phone text, email text, user_id uuid references auth.users(id) on delete set null,
 status text not null default 'active' check (status in ('active','inactive')),
 created_by uuid references auth.users(id) on delete set null,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 unique (id, organization_id)
);
create table patient.guardian_patient_links (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null references core.organizations(id) on delete restrict,
 patient_id uuid not null, guardian_id uuid not null,
 relationship_type text not null default 'unknown'
  check (relationship_type in ('mother','father','parent','grandparent','sibling','relative','foster_parent','legal_representative','guardian','other','unknown')),
 is_primary boolean not null default false, has_legal_authority boolean not null default false,
 may_receive_reports boolean not null default false, may_book_sessions boolean not null default false,
 status text not null default 'active' check (status in ('active','inactive')),
 created_at timestamptz not null default now(),
 unique (id, organization_id), unique (patient_id, guardian_id),
 foreign key (patient_id, organization_id) references patient.records(id, organization_id) on delete restrict,
 foreign key (guardian_id, organization_id) references patient.guardians(id, organization_id) on delete restrict
);
create table patient.guardian_consents (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null references core.organizations(id) on delete restrict,
 patient_id uuid not null, guardian_id uuid not null, guardian_patient_link_id uuid,
 consent_type text not null check (length(btrim(consent_type)) between 2 and 100),
 status text not null default 'pending' check (status in ('pending','granted','denied','withdrawn','expired')),
 signed_at timestamptz, expires_at timestamptz, evidence_document_path text,
 recorded_by uuid references auth.users(id) on delete set null,
 metadata jsonb not null default '{}'::jsonb,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 unique (id, organization_id),
 check (expires_at is null or signed_at is null or expires_at >= signed_at),
 check (status <> 'granted' or signed_at is not null),
 foreign key (patient_id, organization_id) references patient.records(id, organization_id) on delete restrict,
 foreign key (guardian_id, organization_id) references patient.guardians(id, organization_id) on delete restrict,
 foreign key (guardian_patient_link_id, organization_id) references patient.guardian_patient_links(id, organization_id) on delete restrict
);
alter table psychology.guardians add column master_guardian_id uuid;
alter table psychology.patient_guardians add column master_relationship_id uuid;
alter table psychology.consents add column master_consent_id uuid;

insert into patient.guardians (organization_id,full_name,phone,email,user_id,status)
select g.organization_id,g.full_name,g.phone,g.email,g.user_id,g.status
from psychology.guardians g
where not exists (select 1 from patient.guardians pg
 where pg.organization_id=g.organization_id and lower(pg.full_name)=lower(g.full_name)
 and coalesce(pg.email,'')=coalesce(g.email,''));
update psychology.guardians g set master_guardian_id=pg.id
from patient.guardians pg where pg.organization_id=g.organization_id
 and lower(pg.full_name)=lower(g.full_name) and coalesce(pg.email,'')=coalesce(g.email,'');

insert into patient.guardian_patient_links
 (organization_id,patient_id,guardian_id,relationship_type,is_primary,has_legal_authority,may_receive_reports,may_book_sessions,status)
select pg.organization_id,p.master_patient_id,g.master_guardian_id,
 case g.relationship_to_child
  when 'mother' then 'mother' when 'father' then 'father' when 'grandparent' then 'grandparent'
  when 'sibling' then 'sibling' when 'foster_parent' then 'foster_parent'
  when 'legal_representative' then 'legal_representative' when 'guardian' then 'guardian'
  when 'relative' then 'relative' else 'unknown' end,
 pg.is_primary,pg.has_legal_authority,pg.may_receive_reports,pg.may_book_sessions,'active'
from psychology.patient_guardians pg
join psychology.guardians g on g.id=pg.guardian_id and g.organization_id=pg.organization_id
join psychology.patients p on p.id=pg.patient_id and p.organization_id=pg.organization_id
where p.master_patient_id is not null and g.master_guardian_id is not null
on conflict (patient_id,guardian_id) do nothing;

update psychology.patient_guardians old set master_relationship_id=central.id
from psychology.patients p, psychology.guardians g, patient.guardian_patient_links central
where p.id=old.patient_id and p.organization_id=old.organization_id
 and g.id=old.guardian_id and g.organization_id=old.organization_id
 and central.patient_id=p.master_patient_id and central.guardian_id=g.master_guardian_id
 and central.organization_id=old.organization_id;

insert into patient.guardian_consents
 (organization_id,patient_id,guardian_id,guardian_patient_link_id,consent_type,status,signed_at,expires_at,evidence_document_path,recorded_by,metadata,created_at)
select c.organization_id,p.master_patient_id,g.master_guardian_id,link.master_relationship_id,
 c.consent_type,c.status,c.signed_at,c.expires_at,c.document_path,c.recorded_by,
 jsonb_build_object('source_module','psychology','source_consent_id',c.id,'legacy_notes_present',c.notes is not null),c.created_at
from psychology.consents c
join psychology.patients p on p.id=c.patient_id and p.organization_id=c.organization_id
join psychology.guardians g on g.id=c.guardian_id and g.organization_id=c.organization_id
left join psychology.patient_guardians link on link.patient_id=c.patient_id and link.guardian_id=c.guardian_id and link.organization_id=c.organization_id
where p.master_patient_id is not null and g.master_guardian_id is not null
 and not exists (select 1 from patient.guardian_consents cc where cc.metadata->>'source_consent_id'=c.id::text);

update psychology.consents old set master_consent_id=central.id
from patient.guardian_consents central
where central.organization_id=old.organization_id and central.metadata->>'source_consent_id'=old.id::text;

alter table psychology.guardians add constraint psychology_guardians_master_guardian_fk
 foreign key (master_guardian_id,organization_id) references patient.guardians(id,organization_id) on delete restrict;
alter table psychology.patient_guardians add constraint psychology_patient_guardians_master_relationship_fk
 foreign key (master_relationship_id,organization_id) references patient.guardian_patient_links(id,organization_id) on delete restrict;
alter table psychology.consents add constraint psychology_consents_master_consent_fk
 foreign key (master_consent_id,organization_id) references patient.guardian_consents(id,organization_id) on delete restrict;

create index patient_guardians_org_patient_idx on patient.guardian_patient_links(organization_id,patient_id);
create index patient_guardians_org_guardian_idx on patient.guardian_patient_links(organization_id,guardian_id);
create index patient_guardian_consents_patient_status_idx on patient.guardian_consents(organization_id,patient_id,status);
create index patient_guardian_consents_guardian_idx on patient.guardian_consents(organization_id,guardian_id);
create index psychology_guardians_master_idx on psychology.guardians(master_guardian_id,organization_id);
create index psychology_patient_guardians_master_idx on psychology.patient_guardians(master_relationship_id,organization_id);
create index psychology_consents_master_idx on psychology.consents(master_consent_id,organization_id);

alter table patient.guardians enable row level security;
alter table patient.guardians force row level security;
alter table patient.guardian_patient_links enable row level security;
alter table patient.guardian_patient_links force row level security;
alter table patient.guardian_consents enable row level security;
alter table patient.guardian_consents force row level security;
revoke all on patient.guardians,patient.guardian_patient_links,patient.guardian_consents from anon,authenticated;
grant usage on schema patient to service_role;
grant select,insert,update,delete on patient.guardians,patient.guardian_patient_links,patient.guardian_consents to service_role;
create policy patient_guardians_backend_only on patient.guardians for all to service_role using (true) with check (true);
create policy patient_guardian_patient_links_backend_only on patient.guardian_patient_links for all to service_role using (true) with check (true);
create policy patient_guardian_consents_backend_only on patient.guardian_consents for all to service_role using (true) with check (true);
