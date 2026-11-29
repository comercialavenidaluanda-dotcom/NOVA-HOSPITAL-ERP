-- OT-004: strengthen pharmacy RLS and enforce facility-scoped medication workflows.
-- Additive hardening only: no existing records, tables, or permissions are removed.

ALTER TABLE pharmacy.medications FORCE ROW LEVEL SECURITY;
ALTER TABLE pharmacy.suppliers FORCE ROW LEVEL SECURITY;
ALTER TABLE pharmacy.stock_locations FORCE ROW LEVEL SECURITY;
ALTER TABLE pharmacy.stock_lots FORCE ROW LEVEL SECURITY;
ALTER TABLE pharmacy.prescriptions FORCE ROW LEVEL SECURITY;
ALTER TABLE pharmacy.prescription_items FORCE ROW LEVEL SECURITY;
ALTER TABLE pharmacy.dispenses FORCE ROW LEVEL SECURITY;
ALTER TABLE pharmacy.dispense_items FORCE ROW LEVEL SECURITY;
ALTER TABLE pharmacy.stock_movements FORCE ROW LEVEL SECURITY;
ALTER TABLE pharmacy.purchase_orders FORCE ROW LEVEL SECURITY;
ALTER TABLE pharmacy.purchase_order_items FORCE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION pharmacy.dispense_medication(
 p_organization_id uuid,
 p_facility_id uuid,
 p_stock_location_id uuid,
 p_patient_id uuid,
 p_prescription_id uuid,
 p_items jsonb,
 p_notes text DEFAULT NULL
)
RETURNS TABLE(dispense_id uuid, dispense_number text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','pharmacy','core','patient'
AS $function$
declare
 v_department_id uuid; v_dispense_id uuid; v_number text; v_item jsonb;
 v_lot_id uuid; v_med_id uuid; v_qty numeric; v_available numeric; v_cost numeric;
 v_prescription_item_id uuid; v_prescribed numeric; v_dispensed numeric;
 v_prescription_required boolean;
 v_prescription_facility_id uuid;
begin
 if auth.uid() is null then raise exception 'Authentication required' using errcode='28000'; end if;
 if not core.has_org_permission(p_organization_id,'pharmacy.dispense') then raise exception 'Pharmacy dispense permission required' using errcode='42501'; end if;
 if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'At least one dispense item is required' using errcode='22023'; end if;

 select department_id into v_department_id from pharmacy.stock_locations
 where id=p_stock_location_id and organization_id=p_organization_id and facility_id=p_facility_id and status='active';
 if not found or not core.has_facility_department_access(p_organization_id,p_facility_id,v_department_id) then
   raise exception 'No access to selected pharmacy location' using errcode='42501';
 end if;

 if not exists(select 1 from patient.records where id=p_patient_id and organization_id=p_organization_id and record_status<>'merged') then
   raise exception 'Patient not found' using errcode='22023';
 end if;

 if p_prescription_id is not null then
   select facility_id into v_prescription_facility_id
   from pharmacy.prescriptions
   where id=p_prescription_id and organization_id=p_organization_id and patient_id=p_patient_id
     and status in ('active','partially_dispensed')
   for update;
   if not found then raise exception 'Prescription not valid for this patient' using errcode='22023'; end if;
   if v_prescription_facility_id is distinct from p_facility_id then
     raise exception 'Prescription and dispensing facility do not match' using errcode='42501';
   end if;
   if not core.has_facility_department_access(p_organization_id,v_prescription_facility_id,NULL::uuid) then
     raise exception 'No access to prescription facility' using errcode='42501';
   end if;
 end if;

 v_number:='DISP-'||to_char(current_date,'YYYY')||'-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,8));
 insert into pharmacy.dispenses(organization_id,facility_id,stock_location_id,patient_id,prescription_id,dispense_number,dispensed_by,notes)
 values(p_organization_id,p_facility_id,p_stock_location_id,p_patient_id,p_prescription_id,v_number,auth.uid(),p_notes)
 returning id into v_dispense_id;

 for v_item in select value from jsonb_array_elements(p_items) loop
  v_lot_id:=(v_item->>'stock_lot_id')::uuid;
  v_med_id:=(v_item->>'medication_id')::uuid;
  v_qty:=(v_item->>'quantity')::numeric;
  v_prescription_item_id:=nullif(v_item->>'prescription_item_id','')::uuid;
  if v_qty is null or v_qty<=0 then raise exception 'Invalid dispense quantity' using errcode='22023'; end if;

  select l.quantity_available,l.unit_cost into v_available,v_cost
  from pharmacy.stock_lots l
  where l.id=v_lot_id and l.organization_id=p_organization_id and l.facility_id=p_facility_id
    and l.stock_location_id=p_stock_location_id and l.medication_id=v_med_id
    and l.status='available' and l.expiry_date>current_date
  for update;
  if not found or v_available<v_qty then raise exception 'Insufficient stock or expired/unavailable lot: %',v_lot_id using errcode='23514'; end if;

  select requires_prescription into v_prescription_required
  from pharmacy.medications where id=v_med_id and organization_id=p_organization_id and active;
  if not found then raise exception 'Medication not found or inactive' using errcode='22023'; end if;
  if v_prescription_required and p_prescription_id is null then
    raise exception 'This medication requires a valid prescription' using errcode='23514';
  end if;

  if v_prescription_item_id is not null then
   select quantity_prescribed,quantity_dispensed into v_prescribed,v_dispensed
   from pharmacy.prescription_items
   where id=v_prescription_item_id and organization_id=p_organization_id
     and prescription_id=p_prescription_id and medication_id=v_med_id
     and status in ('active','partially_dispensed')
   for update;
   if not found or (v_prescribed-v_dispensed)<v_qty then
     raise exception 'Dispense exceeds the remaining prescribed quantity' using errcode='23514';
   end if;
   update pharmacy.prescription_items
   set quantity_dispensed=quantity_dispensed+v_qty,
       status=case when quantity_dispensed+v_qty>=quantity_prescribed then 'dispensed' else 'partially_dispensed' end,
       updated_at=now()
   where id=v_prescription_item_id;
  elsif p_prescription_id is not null then
   raise exception 'Select the matching prescription item for each prescribed medication' using errcode='23514';
  end if;

  update pharmacy.stock_lots
  set quantity_available=quantity_available-v_qty,
      status=case when quantity_available-v_qty=0 then 'depleted' else 'available' end,
      updated_at=now()
  where id=v_lot_id;

  insert into pharmacy.dispense_items(organization_id,dispense_id,prescription_item_id,medication_id,stock_lot_id,quantity,unit_cost_snapshot)
  values(p_organization_id,v_dispense_id,v_prescription_item_id,v_med_id,v_lot_id,v_qty,v_cost);

  insert into pharmacy.stock_movements(organization_id,facility_id,stock_location_id,stock_lot_id,medication_id,movement_type,quantity_delta,reference_type,reference_id,performed_by)
  values(p_organization_id,p_facility_id,p_stock_location_id,v_lot_id,v_med_id,'dispense',-v_qty,'dispense',v_dispense_id,auth.uid());
 end loop;

 if p_prescription_id is not null then
  update pharmacy.prescriptions p set status=case
    when not exists(select 1 from pharmacy.prescription_items i where i.prescription_id=p.id and i.status in ('active','partially_dispensed')) then 'dispensed'
    when exists(select 1 from pharmacy.prescription_items i where i.prescription_id=p.id and i.quantity_dispensed>0) then 'partially_dispensed'
    else p.status end,updated_at=now()
  where p.id=p_prescription_id;
 end if;
 return query select v_dispense_id,v_number;
end
$function$;

CREATE OR REPLACE FUNCTION public.api_pharmacy_workspace(p_organization_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SET search_path TO 'pg_catalog'
AS $function$
declare v_result jsonb;
begin
 if auth.uid() is null then raise exception 'Authentication required' using errcode='28000'; end if;
 if not core.has_org_permission(p_organization_id,'pharmacy.read') then
   raise exception 'Pharmacy read permission required' using errcode='42501';
 end if;

 select jsonb_build_object(
  'medications',coalesce((select jsonb_agg(to_jsonb(m) order by m.generic_name)
    from pharmacy.medications m where m.organization_id=p_organization_id),'[]'::jsonb),
  'suppliers',coalesce((select jsonb_agg(to_jsonb(s) order by s.legal_name)
    from pharmacy.suppliers s where s.organization_id=p_organization_id),'[]'::jsonb),
  'locations',coalesce((select jsonb_agg(to_jsonb(l)||jsonb_build_object('facility_name',f.name,'department_name',d.name) order by l.location_name)
    from pharmacy.stock_locations l
    join core.facilities f on f.id=l.facility_id
    left join core.departments d on d.id=l.department_id
    where l.organization_id=p_organization_id
      and core.has_facility_department_access(p_organization_id,l.facility_id,l.department_id)),'[]'::jsonb),
  'lots',coalesce((select jsonb_agg(to_jsonb(l) order by l.expiry_date)
    from pharmacy.stock_lots l
    join pharmacy.stock_locations sl on sl.id=l.stock_location_id
    where l.organization_id=p_organization_id
      and core.has_facility_department_access(p_organization_id,l.facility_id,sl.department_id)),'[]'::jsonb),
  'prescriptions',coalesce((select jsonb_agg(to_jsonb(p) order by p.prescribed_at desc)
    from pharmacy.prescriptions p
    where p.organization_id=p_organization_id and p.status in ('active','partially_dispensed')
      and core.has_facility_department_access(p_organization_id,p.facility_id,NULL::uuid)),'[]'::jsonb),
  'prescription_items',coalesce((select jsonb_agg(to_jsonb(i))
    from pharmacy.prescription_items i
    join pharmacy.prescriptions p on p.id=i.prescription_id
    where i.organization_id=p_organization_id and p.status in ('active','partially_dispensed')
      and i.status in ('active','partially_dispensed')
      and core.has_facility_department_access(p_organization_id,p.facility_id,NULL::uuid)),'[]'::jsonb),
  'purchase_orders',coalesce((select jsonb_agg(to_jsonb(o)||jsonb_build_object('supplier_name',s.legal_name,'items',
    (select coalesce(jsonb_agg(to_jsonb(i)||jsonb_build_object('medication_name',m.generic_name,'strength',m.strength)),'[]'::jsonb)
     from pharmacy.purchase_order_items i
     join pharmacy.medications m on m.id=i.medication_id
     where i.purchase_order_id=o.id and i.organization_id=p_organization_id))
    order by o.order_date desc)
    from pharmacy.purchase_orders o
    join pharmacy.suppliers s on s.id=o.supplier_id
    where o.organization_id=p_organization_id
      and core.has_facility_department_access(p_organization_id,o.facility_id,NULL::uuid)),'[]'::jsonb),
  'facilities',coalesce((select jsonb_agg(jsonb_build_object('id',x.facility_id,'name',x.facility_name) order by x.facility_name)
    from (select distinct facility_id,facility_name from public.api_get_reception_departments(p_organization_id)) x),'[]'::jsonb),
  'departments',coalesce((select jsonb_agg(jsonb_build_object('id',x.department_id,'name',x.department_name,'department_type',x.department_type) order by x.department_name)
    from (select distinct department_id,department_name,department_type from public.api_get_reception_departments(p_organization_id)) x),'[]'::jsonb)
 ) into v_result;
 return v_result;
end
$function$;
