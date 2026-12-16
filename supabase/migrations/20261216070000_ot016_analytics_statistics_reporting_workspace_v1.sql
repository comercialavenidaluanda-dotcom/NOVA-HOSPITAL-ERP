CREATE OR REPLACE FUNCTION core.get_organization_reporting_analytics(p_organization_id uuid, p_period text DEFAULT '30d'::text, p_facility_id uuid DEFAULT NULL::uuid, p_department_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
 v_today date := (now() at time zone 'Africa/Luanda')::date;
 v_start date;
 v_bucket text;
 v_result jsonb;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
 IF NOT core.has_org_permission(p_organization_id,'reports.read') THEN
  RAISE EXCEPTION 'Insufficient permission to view institutional reports';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM core.organizations o WHERE o.id=p_organization_id AND o.status='active') THEN
  RAISE EXCEPTION 'Organization not found or inactive';
 END IF;
 IF p_period NOT IN ('7d','30d','6m','12m') THEN RAISE EXCEPTION 'Invalid reporting period'; END IF;
 IF p_facility_id IS NOT NULL AND NOT EXISTS(
  SELECT 1 FROM core.facilities f WHERE f.id=p_facility_id AND f.organization_id=p_organization_id AND f.status='active'
 ) THEN RAISE EXCEPTION 'Facility is outside the selected organization'; END IF;
 IF p_department_id IS NOT NULL AND NOT EXISTS(
  SELECT 1 FROM core.departments d
  WHERE d.id=p_department_id AND d.organization_id=p_organization_id AND d.status='active'
   AND (p_facility_id IS NULL OR d.facility_id=p_facility_id)
 ) THEN RAISE EXCEPTION 'Department is outside the selected organization or facility'; END IF;

 IF p_period='7d' THEN v_start:=v_today-6;v_bucket:='day';
 ELSIF p_period='30d' THEN v_start:=v_today-29;v_bucket:='day';
 ELSIF p_period='6m' THEN v_start:=(date_trunc('month',v_today::timestamp)-interval '5 months')::date;v_bucket:='month';
 ELSE v_start:=(date_trunc('month',v_today::timestamp)-interval '11 months')::date;v_bucket:='month';
 END IF;

 WITH buckets AS (
  SELECT gs::date bucket_start FROM generate_series(
   CASE WHEN v_bucket='month' THEN date_trunc('month',v_start::timestamp)::date ELSE v_start END,
   CASE WHEN v_bucket='month' THEN date_trunc('month',v_today::timestamp)::date ELSE v_today END,
   CASE WHEN v_bucket='month' THEN interval '1 month' ELSE interval '1 day' END
  ) gs
 ),
 series AS (
  SELECT b.bucket_start,
   (SELECT count(*) FROM patient.records p
    WHERE p.organization_id=p_organization_id
     AND (p.created_at AT TIME ZONE 'Africa/Luanda')::date>=b.bucket_start
     AND (p.created_at AT TIME ZONE 'Africa/Luanda')::date<b.bucket_start+CASE WHEN v_bucket='month' THEN interval '1 month' ELSE interval '1 day' END) patients,
   (SELECT count(*) FROM clinical.encounters e
    WHERE e.organization_id=p_organization_id
     AND (p_facility_id IS NULL OR e.facility_id=p_facility_id)
     AND (p_department_id IS NULL OR e.department_id=p_department_id)
     AND (e.opened_at AT TIME ZONE 'Africa/Luanda')::date>=b.bucket_start
     AND (e.opened_at AT TIME ZONE 'Africa/Luanda')::date<b.bucket_start+CASE WHEN v_bucket='month' THEN interval '1 month' ELSE interval '1 day' END) encounters,
   (SELECT count(*) FROM patient.reception_visits rv
    WHERE rv.organization_id=p_organization_id
     AND (p_facility_id IS NULL OR rv.facility_id=p_facility_id)
     AND (p_department_id IS NULL OR rv.department_id=p_department_id)
     AND rv.arrived_at IS NOT NULL
     AND (rv.arrived_at AT TIME ZONE 'Africa/Luanda')::date>=b.bucket_start
     AND (rv.arrived_at AT TIME ZONE 'Africa/Luanda')::date<b.bucket_start+CASE WHEN v_bucket='month' THEN interval '1 month' ELSE interval '1 day' END) reception_visits,
   (SELECT count(*) FROM hospital.inpatient_admissions ia
    WHERE ia.organization_id=p_organization_id
     AND (p_facility_id IS NULL OR ia.facility_id=p_facility_id)
     AND (p_department_id IS NULL OR ia.department_id=p_department_id)
     AND (ia.admitted_at AT TIME ZONE 'Africa/Luanda')::date>=b.bucket_start
     AND (ia.admitted_at AT TIME ZONE 'Africa/Luanda')::date<b.bucket_start+CASE WHEN v_bucket='month' THEN interval '1 month' ELSE interval '1 day' END) admissions,
   (SELECT count(*) FROM clinical.diagnostic_orders x
    WHERE x.organization_id=p_organization_id
     AND (p_facility_id IS NULL OR x.facility_id=p_facility_id)
     AND (p_department_id IS NULL OR x.department_id=p_department_id)
     AND (x.requested_at AT TIME ZONE 'Africa/Luanda')::date>=b.bucket_start
     AND (x.requested_at AT TIME ZONE 'Africa/Luanda')::date<b.bucket_start+CASE WHEN v_bucket='month' THEN interval '1 month' ELSE interval '1 day' END) diagnostic_orders,
   (SELECT count(*) FROM hospital.maintenance_requests mr
    WHERE mr.organization_id=p_organization_id
     AND (p_facility_id IS NULL OR mr.facility_id=p_facility_id)
     AND (p_department_id IS NULL OR mr.department_id=p_department_id)
     AND (mr.requested_at AT TIME ZONE 'Africa/Luanda')::date>=b.bucket_start
     AND (mr.requested_at AT TIME ZONE 'Africa/Luanda')::date<b.bucket_start+CASE WHEN v_bucket='month' THEN interval '1 month' ELSE interval '1 day' END) maintenance_requests,
   (SELECT count(*) FROM hospital.it_support_tickets t
    WHERE t.organization_id=p_organization_id
     AND (p_facility_id IS NULL OR t.facility_id=p_facility_id)
     AND (p_department_id IS NULL OR t.department_id=p_department_id)
     AND (t.created_at AT TIME ZONE 'Africa/Luanda')::date>=b.bucket_start
     AND (t.created_at AT TIME ZONE 'Africa/Luanda')::date<b.bucket_start+CASE WHEN v_bucket='month' THEN interval '1 month' ELSE interval '1 day' END) helpdesk_tickets
  FROM buckets b
 ),
 totals AS (
  SELECT
   (SELECT count(*) FROM patient.records p WHERE p.organization_id=p_organization_id AND (p.created_at AT TIME ZONE 'Africa/Luanda')::date BETWEEN v_start AND v_today) new_patients,
   (SELECT count(*) FROM clinical.encounters e WHERE e.organization_id=p_organization_id AND (p_facility_id IS NULL OR e.facility_id=p_facility_id) AND (p_department_id IS NULL OR e.department_id=p_department_id) AND (e.opened_at AT TIME ZONE 'Africa/Luanda')::date BETWEEN v_start AND v_today) encounters,
   (SELECT count(*) FROM patient.reception_visits rv WHERE rv.organization_id=p_organization_id AND (p_facility_id IS NULL OR rv.facility_id=p_facility_id) AND (p_department_id IS NULL OR rv.department_id=p_department_id) AND rv.arrived_at IS NOT NULL AND (rv.arrived_at AT TIME ZONE 'Africa/Luanda')::date BETWEEN v_start AND v_today) reception_visits,
   (SELECT count(*) FROM hospital.inpatient_admissions ia WHERE ia.organization_id=p_organization_id AND (p_facility_id IS NULL OR ia.facility_id=p_facility_id) AND (p_department_id IS NULL OR ia.department_id=p_department_id) AND (ia.admitted_at AT TIME ZONE 'Africa/Luanda')::date BETWEEN v_start AND v_today) admissions,
   (SELECT count(*) FROM hospital.inpatient_admissions ia WHERE ia.organization_id=p_organization_id AND ia.status='admitted' AND (p_facility_id IS NULL OR ia.facility_id=p_facility_id) AND (p_department_id IS NULL OR ia.department_id=p_department_id)) active_admissions,
   (SELECT count(*) FROM clinical.diagnostic_orders x WHERE x.organization_id=p_organization_id AND (p_facility_id IS NULL OR x.facility_id=p_facility_id) AND (p_department_id IS NULL OR x.department_id=p_department_id) AND (x.requested_at AT TIME ZONE 'Africa/Luanda')::date BETWEEN v_start AND v_today) diagnostic_orders,
   (SELECT count(*) FROM finance.invoices i WHERE i.organization_id=p_organization_id AND i.invoice_type IN ('invoice','invoice_receipt','debit_note') AND i.status IN ('issued','partially_paid','paid','overdue') AND i.issue_date BETWEEN v_start AND v_today) invoices_issued,
   (SELECT coalesce(sum(i.total_amount),0) FROM finance.invoices i WHERE i.organization_id=p_organization_id AND i.invoice_type IN ('invoice','invoice_receipt','debit_note') AND i.status IN ('issued','partially_paid','paid','overdue') AND i.issue_date BETWEEN v_start AND v_today) invoiced_amount,
   (SELECT count(*) FROM finance.payments pay WHERE pay.organization_id=p_organization_id AND pay.status='posted' AND (pay.received_at AT TIME ZONE 'Africa/Luanda')::date BETWEEN v_start AND v_today) payments_count,
   (SELECT coalesce(sum(pay.amount),0) FROM finance.payments pay WHERE pay.organization_id=p_organization_id AND pay.status='posted' AND (pay.received_at AT TIME ZONE 'Africa/Luanda')::date BETWEEN v_start AND v_today) payments_received,
   (SELECT count(*) FROM hospital.maintenance_requests mr WHERE mr.organization_id=p_organization_id AND (p_facility_id IS NULL OR mr.facility_id=p_facility_id) AND (p_department_id IS NULL OR mr.department_id=p_department_id) AND (mr.requested_at AT TIME ZONE 'Africa/Luanda')::date BETWEEN v_start AND v_today) maintenance_requests,
   (SELECT count(*) FROM hospital.maintenance_requests mr WHERE mr.organization_id=p_organization_id AND mr.status IN ('submitted','triage','approved') AND (p_facility_id IS NULL OR mr.facility_id=p_facility_id) AND (p_department_id IS NULL OR mr.department_id=p_department_id)) maintenance_open,
   (SELECT count(*) FROM hospital.maintenance_work_orders wo WHERE wo.organization_id=p_organization_id AND wo.status NOT IN ('completed','validated','cancelled') AND (p_facility_id IS NULL OR wo.facility_id=p_facility_id) AND (p_department_id IS NULL OR wo.department_id=p_department_id)) work_orders_open,
   (SELECT count(*) FROM hospital.it_support_tickets t WHERE t.organization_id=p_organization_id AND (p_facility_id IS NULL OR t.facility_id=p_facility_id) AND (p_department_id IS NULL OR t.department_id=p_department_id) AND (t.created_at AT TIME ZONE 'Africa/Luanda')::date BETWEEN v_start AND v_today) helpdesk_tickets,
   (SELECT count(*) FROM hospital.it_support_tickets t WHERE t.organization_id=p_organization_id AND t.status NOT IN ('resolved','closed') AND (p_facility_id IS NULL OR t.facility_id=p_facility_id) AND (p_department_id IS NULL OR t.department_id=p_department_id)) helpdesk_open
 ),
 beds AS (
  SELECT count(*) FILTER(WHERE is_active AND status='occupied') occupied,
   count(*) FILTER(WHERE is_active AND status='available') available,
   count(*) FILTER(WHERE is_active AND status='reserved') reserved,
   count(*) FILTER(WHERE is_active AND status='cleaning') cleaning,
   count(*) FILTER(WHERE is_active AND status IN ('maintenance','out_of_service')) unavailable,
   count(*) FILTER(WHERE is_active AND status NOT IN ('maintenance','out_of_service')) operational
  FROM hospital.beds b WHERE b.organization_id=p_organization_id AND (p_facility_id IS NULL OR b.facility_id=p_facility_id)
 )
 SELECT jsonb_build_object(
  'period',p_period,'period_start',v_start,'period_end',v_today,'generated_at',now(),
  'filters',jsonb_build_object('facility_id',p_facility_id,'department_id',p_department_id),
  'totals',to_jsonb(totals),
  'capacity',jsonb_build_object('occupied_beds',beds.occupied,'available_beds',beds.available,'reserved_beds',beds.reserved,'cleaning_beds',beds.cleaning,'unavailable_beds',beds.unavailable,'operational_beds',beds.operational,'occupancy_rate',CASE WHEN beds.operational>0 THEN round((beds.occupied::numeric/beds.operational)*100,1) ELSE NULL END),
  'series',coalesce((SELECT jsonb_agg(jsonb_build_object('date',bucket_start,'label',CASE WHEN v_bucket='month' THEN to_char(bucket_start,'MM/YYYY') ELSE to_char(bucket_start,'DD/MM') END,'patients',patients,'encounters',encounters,'reception_visits',reception_visits,'admissions',admissions,'diagnostic_orders',diagnostic_orders,'maintenance_requests',maintenance_requests,'helpdesk_tickets',helpdesk_tickets) ORDER BY bucket_start) FROM series),'[]'::jsonb),
  'breakdowns',jsonb_build_object(
   'diagnostics',coalesce((SELECT jsonb_agg(jsonb_build_object('status',s.status,'count',s.n) ORDER BY s.status) FROM (SELECT status,count(*) n FROM clinical.diagnostic_orders x WHERE x.organization_id=p_organization_id AND (p_facility_id IS NULL OR x.facility_id=p_facility_id) AND (p_department_id IS NULL OR x.department_id=p_department_id) AND (x.requested_at AT TIME ZONE 'Africa/Luanda')::date BETWEEN v_start AND v_today GROUP BY status) s),'[]'::jsonb),
   'maintenance',coalesce((SELECT jsonb_agg(jsonb_build_object('status',s.status,'count',s.n) ORDER BY s.status) FROM (SELECT status,count(*) n FROM hospital.maintenance_requests mr WHERE mr.organization_id=p_organization_id AND (p_facility_id IS NULL OR mr.facility_id=p_facility_id) AND (p_department_id IS NULL OR mr.department_id=p_department_id) AND (mr.requested_at AT TIME ZONE 'Africa/Luanda')::date BETWEEN v_start AND v_today GROUP BY status) s),'[]'::jsonb),
   'helpdesk',coalesce((SELECT jsonb_agg(jsonb_build_object('status',s.status,'count',s.n) ORDER BY s.status) FROM (SELECT status,count(*) n FROM hospital.it_support_tickets t WHERE t.organization_id=p_organization_id AND (p_facility_id IS NULL OR t.facility_id=p_facility_id) AND (p_department_id IS NULL OR t.department_id=p_department_id) AND (t.created_at AT TIME ZONE 'Africa/Luanda')::date BETWEEN v_start AND v_today GROUP BY status) s),'[]'::jsonb)
  ),
  'scope_notes',jsonb_build_array(
   'Os indicadores de pacientes e os indicadores financeiros são apresentados ao nível da instituição, porque as respectivas fontes não têm actualmente uma dimensão de unidade/departamento uniforme.',
   'Os restantes indicadores respeitam os filtros de unidade e departamento quando a origem do registo contém essas associações.',
   'Os resultados são agregados e não incluem nomes, identificadores ou dados clínicos individuais.'
  )
 ) INTO v_result FROM totals,beds;
 RETURN v_result;
END;
$function$


CREATE OR REPLACE FUNCTION public.get_organization_reporting_analytics(p_organization_id uuid, p_period text DEFAULT '30d'::text, p_facility_id uuid DEFAULT NULL::uuid, p_department_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO ''
AS $function$ SELECT core.get_organization_reporting_analytics(p_organization_id,p_period,p_facility_id,p_department_id); $function$

REVOKE ALL ON FUNCTION core.get_organization_reporting_analytics(uuid,text,uuid,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION core.get_organization_reporting_analytics(uuid,text,uuid,uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.get_organization_reporting_analytics(uuid,text,uuid,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.get_organization_reporting_analytics(uuid,text,uuid,uuid) TO authenticated;
