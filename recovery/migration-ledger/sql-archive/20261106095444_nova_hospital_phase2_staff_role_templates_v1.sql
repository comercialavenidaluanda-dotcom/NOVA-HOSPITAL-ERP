
begin;

insert into core.roles(organization_id,role_key,display_name,description,is_system,status)
select o.id,v.role_key,v.display_name,v.description,true,'active'
from core.organizations o
cross join (values
 ('hospital_admin','Hospital Administrator','Administrative access to hospital structure and staff'),
 ('department_manager','Department Manager','Manage assigned department services and professionals'),
 ('physician','Physician','Read access to assigned hospital structure'),
 ('nurse','Nurse','Read access to assigned hospital structure'),
 ('diagnostic_technician','Diagnostic Technician','Read access to assigned diagnostic department'),
 ('pharmacist','Pharmacist','Read access to assigned pharmacy department'),
 ('receptionist','Receptionist','Read access to service catalog and staff directory')
) as v(role_key,display_name,description)
where o.slug='nova-hospital-teste'
on conflict (organization_id,role_key) do nothing;

with role_map(role_key,permission_code) as (
 values
 ('hospital_admin','org.read'),('hospital_admin','facilities.read'),('hospital_admin','departments.read'),
 ('hospital_admin','users.read'),('hospital_admin','roles.read'),('hospital_admin','audit.read'),
 ('hospital_admin','professionals.read'),('hospital_admin','professionals.manage'),
 ('hospital_admin','services.read'),('hospital_admin','services.manage'),
 ('department_manager','org.read'),('department_manager','facilities.read'),('department_manager','departments.read'),
 ('department_manager','professionals.read'),('department_manager','professionals.manage'),
 ('department_manager','services.read'),('department_manager','services.manage'),
 ('physician','org.read'),('physician','facilities.read'),('physician','departments.read'),
 ('physician','professionals.read'),('physician','services.read'),
 ('nurse','org.read'),('nurse','facilities.read'),('nurse','departments.read'),
 ('nurse','professionals.read'),('nurse','services.read'),
 ('diagnostic_technician','org.read'),('diagnostic_technician','facilities.read'),('diagnostic_technician','departments.read'),
 ('diagnostic_technician','professionals.read'),('diagnostic_technician','services.read'),
 ('pharmacist','org.read'),('pharmacist','facilities.read'),('pharmacist','departments.read'),
 ('pharmacist','professionals.read'),('pharmacist','services.read'),
 ('receptionist','org.read'),('receptionist','facilities.read'),('receptionist','departments.read'),
 ('receptionist','professionals.read'),('receptionist','services.read')
)
insert into core.role_permissions(role_id,permission_id)
select r.id,p.id
from core.roles r
join core.organizations o on o.id=r.organization_id
join role_map rm on rm.role_key=r.role_key
join core.permissions p on p.permission_code=rm.permission_code
where o.slug='nova-hospital-teste'
on conflict do nothing;

commit;
