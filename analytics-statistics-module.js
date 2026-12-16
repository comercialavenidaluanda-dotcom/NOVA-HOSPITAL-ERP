/* OT-016 — Análises e Estatísticas institucionais.
 * Indicadores agregados; a autorização e o isolamento multi-instituição são validados no RPC.
 */
(function(){
 'use strict';
 const api=()=>window.NOVA_ERP_API;
 const state={period:'30d',facility:'',department:'',data:null,loading:false};
 const esc=v=>api().esc(String(v==null?'':v));
 const fmt=v=>new Intl.NumberFormat('pt-AO',{maximumFractionDigits:0}).format(Number(v)||0);
 const money=v=>new Intl.NumberFormat('pt-AO',{style:'currency',currency:'AOA',maximumFractionDigits:0}).format(Number(v)||0);
 function render(){
  return api().pageHead('Análises e Estatísticas','Indicadores institucionais agregados para apoiar a gestão clínica, hospitalar, financeira e operacional.',
   '<button class="btn btn-outline small" id="analyticsExport" type="button">Exportar CSV</button><button class="btn btn-outline small" id="analyticsRefresh" type="button">↻ Actualizar</button>')+
  '<section class="panel"><div class="panel-head"><div><h2>Filtros de análise</h2><p class="small muted">Seleccione o período, a unidade e o departamento. Os indicadores financeiros e de novos pacientes permanecem ao nível institucional, devido à estrutura actual das fontes.</p></div></div>'+
  '<div class="toolbar"><label class="small muted" for="analyticsPeriod">Período</label><select id="analyticsPeriod"><option value="7d">Últimos 7 dias</option><option value="30d" selected>Últimos 30 dias</option><option value="6m">Últimos 6 meses</option><option value="12m">Últimos 12 meses</option></select>'+
  '<label class="small muted" for="analyticsFacility">Unidade</label><select id="analyticsFacility"><option value="">Todas as unidades</option></select>'+
  '<label class="small muted" for="analyticsDepartment">Departamento</label><select id="analyticsDepartment"><option value="">Todos os departamentos</option></select></div>'+
  '<div id="analyticsStatus" class="notice" style="margin-top:14px">A preparar indicadores autorizados…</div></section>'+
  '<div class="dashboard-section-title"><div><span class="chart-eyebrow">RESUMO DO PERÍODO</span><h2>Indicadores principais</h2><p>Valores calculados a partir dos registos existentes no Supabase.</p></div><span id="analyticsPeriodLabel" class="small muted">—</span></div>'+
  '<div class="grid dashboard-kpis" id="analyticsKpis">'+
   stat('Novos pacientes','analyticsPatients','Registos criados no período')+
   stat('Episódios clínicos','analyticsEncounters','Episódios abertos no período')+
   stat('Atendimentos','analyticsReception','Chegadas registadas')+
   stat('Admissões','analyticsAdmissions','Admissões no período')+
   stat('Internamentos activos','analyticsActiveAdmissions','Em curso')+
   stat('Exames solicitados','analyticsDiagnostics','Pedidos de diagnóstico')+
   stat('Facturação emitida','analyticsInvoices','Montante AOA · instituição')+
   stat('Pagamentos recebidos','analyticsPayments','Montante AOA · instituição')+
  '</div>'+
  '<div class="dashboard-section-title"><div><span class="chart-eyebrow">EVOLUÇÃO TEMPORAL</span><h2>Actividade por período</h2><p>Novos pacientes, episódios, atendimentos e pedidos de diagnóstico.</p></div></div>'+
  '<section class="panel dashboard-trend-panel"><div id="analyticsTrend"><div class="chart-empty">A carregar séries temporais…</div></div></section>'+
  '<div class="dashboard-charts">'+
   '<section class="panel"><h2>Capacidade de internamento</h2><p class="small muted">Estado das camas activas na unidade seleccionada ou na instituição.</p><div id="analyticsCapacity" class="chart-empty">A calcular ocupação…</div></section>'+
   '<section class="panel"><h2>Manutenção e Helpdesk</h2><p class="small muted">Pedidos e tickets registados no período.</p><div id="analyticsOperations" class="chart-empty">A calcular actividade operacional…</div></section>'+
  '</div>'+
  '<div class="dashboard-charts">'+
   '<section class="panel"><h2>Estado dos exames</h2><div id="analyticsDiagnosticBreakdown" class="chart-empty">A carregar…</div></section>'+
   '<section class="panel"><h2>Estado dos pedidos de manutenção</h2><div id="analyticsMaintenanceBreakdown" class="chart-empty">A carregar…</div></section>'+
   '<section class="panel"><h2>Estado dos tickets Helpdesk</h2><div id="analyticsHelpdeskBreakdown" class="chart-empty">A carregar…</div></section>'+
   '<section class="panel"><h2>Notas sobre os indicadores</h2><ul class="small muted" id="analyticsNotes"><li>Os indicadores são agregados e respeitam a autorização institucional.</li></ul></section>'+
  '</div>';
 }
 function stat(label,id,hint){return '<div class="stat"><div class="label">'+esc(label)+'</div><div class="value" id="'+id+'">—</div><div class="hint">'+esc(hint)+'</div></div>';}
 function statusRows(hostId,rows){
  const host=api().$(hostId);if(!host)return;
  if(!Array.isArray(rows)||!rows.length){host.innerHTML='<div class="empty">Sem registos neste período.</div>';return;}
  const total=rows.reduce((n,r)=>n+Number(r.count||0),0);
  host.innerHTML='<div class="table-wrap"><table><thead><tr><th>Estado</th><th>Quantidade</th><th>Distribuição</th></tr></thead><tbody>'+
   rows.map(r=>{const n=Number(r.count)||0,pct=total?Math.round(n/total*100):0;return '<tr><td>'+esc(r.status||'—')+'</td><td>'+fmt(n)+'</td><td><div style="height:8px;background:#edf2f8;border-radius:10px;overflow:hidden;min-width:90px"><span style="display:block;height:8px;width:'+pct+'%;background:#3277c8;border-radius:10px"></span></div><span class="small muted">'+pct+'%</span></td></tr>';}).join('')+
   '</tbody></table></div>';
 }
 function paint(data){
  const t=data.totals||{},cap=data.capacity||{},$=api().$;
  const exportButton=$('analyticsExport');if(exportButton)exportButton.hidden=data.can_export!==true;
  const values={
   analyticsPatients:fmt(t.new_patients),analyticsEncounters:fmt(t.encounters),
   analyticsReception:fmt(t.reception_visits),analyticsAdmissions:fmt(t.admissions),
   analyticsActiveAdmissions:fmt(t.active_admissions),analyticsDiagnostics:fmt(t.diagnostic_orders),
   analyticsInvoices:money(t.invoiced_amount),analyticsPayments:money(t.payments_received)
  };
  Object.entries(values).forEach(([id,v])=>{if($(id))$(id).textContent=v;});
  if($('analyticsPeriodLabel'))$('analyticsPeriodLabel').textContent='De '+new Date(data.period_start+'T12:00:00').toLocaleDateString('pt-AO')+' a '+new Date(data.period_end+'T12:00:00').toLocaleDateString('pt-AO');
  const series=Array.isArray(data.series)?data.series:[];
  if($('analyticsTrend')){
   if(!series.length)$('analyticsTrend').innerHTML='<div class="empty">Não existem dados temporais para apresentar.</div>';
   else{
    const max=Math.max(1,...series.flatMap(r=>[Number(r.encounters)||0,Number(r.reception_visits)||0,Number(r.diagnostic_orders)||0,Number(r.patients)||0]));
    const width=900,height=250,left=42,right=14,top=14,bottom=45,innerW=width-left-right,innerH=height-top-bottom,step=innerW/series.length,barW=Math.max(3,Math.min(14,step/5));
    const keys=[['encounters','#315fbb'],['reception_visits','#159b78'],['diagnostic_orders','#d18a35'],['patients','#8657b5']];
    const bars=series.map((r,i)=>keys.map((k,j)=>{const v=Number(r[k[0]])||0,h=innerH*v/max,x=left+i*step+step/2+(j-1.5)*(barW+2)-barW/2,y=top+innerH-h;return '<rect x="'+x.toFixed(1)+'" y="'+y.toFixed(1)+'" width="'+barW.toFixed(1)+'" height="'+Math.max(1,h).toFixed(1)+'" rx="2" fill="'+k[1]+'"><title>'+esc(r.label)+' · '+esc(k[0])+': '+v+'</title></rect>';}).join('')+'<text x="'+(left+i*step+step/2).toFixed(1)+'" y="'+(height-16)+'" text-anchor="middle" font-size="10" fill="currentColor">'+esc(r.label)+'</text>').join('');
    const legend=keys.map(k=>'<span><i style="display:inline-block;width:9px;height:9px;border-radius:3px;background:'+k[1]+';margin-right:5px"></i>'+({encounters:'Episódios',reception_visits:'Atendimentos',diagnostic_orders:'Exames',patients:'Novos pacientes'}[k[0]])+'</span>').join('');
    $('analyticsTrend').innerHTML='<div style="overflow-x:auto"><svg class="trend-svg" viewBox="0 0 '+width+' '+height+'" role="img" aria-label="Evolução temporal dos indicadores">'+[0,1,2,3,4].map(i=>{const y=top+innerH*i/4;return '<line x1="'+left+'" y1="'+y+'" x2="'+(width-right)+'" y2="'+y+'" stroke="currentColor" opacity=".10"/><text x="'+(left-8)+'" y="'+(y+4)+'" text-anchor="end" font-size="10" fill="currentColor">'+Math.round(max*(4-i)/4)+'</text>';}).join('')+bars+'</svg></div><div class="trend-legend">'+legend+'</div>';
   }
  }
  if($('analyticsCapacity')){
   const occ=cap.occupancy_rate;
   $('analyticsCapacity').innerHTML='<div class="grid" style="grid-template-columns:repeat(2,minmax(0,1fr));gap:10px">'+
    [['Ocupação',occ==null?'—':Number(occ).toLocaleString('pt-AO')+'%'],['Camas operacionais',fmt(cap.operational_beds)],['Ocupadas',fmt(cap.occupied_beds)],['Disponíveis',fmt(cap.available_beds)],['Reservadas',fmt(cap.reserved_beds)],['Indisponíveis',fmt(cap.unavailable_beds)]].map(x=>'<div class="stat"><div class="label">'+x[0]+'</div><div class="value">'+x[1]+'</div></div>').join('')+'</div>';
  }
  if($('analyticsOperations'))$('analyticsOperations').innerHTML='<div class="grid" style="grid-template-columns:repeat(2,minmax(0,1fr));gap:10px">'+
   [['Pedidos manutenção',t.maintenance_requests],['Pedidos manutenção em aberto',t.maintenance_open],['Ordens de trabalho em aberto',t.work_orders_open],['Tickets Helpdesk',t.helpdesk_tickets],['Tickets Helpdesk em aberto',t.helpdesk_open]].map(x=>'<div class="stat"><div class="label">'+x[0]+'</div><div class="value">'+fmt(x[1])+'</div></div>').join('')+'</div>';
  statusRows('analyticsDiagnosticBreakdown',data.breakdowns?.diagnostics);
  statusRows('analyticsMaintenanceBreakdown',data.breakdowns?.maintenance);
  statusRows('analyticsHelpdeskBreakdown',data.breakdowns?.helpdesk);
  if($('analyticsNotes'))$('analyticsNotes').innerHTML=(data.scope_notes||[]).map(n=>'<li>'+esc(n)+'</li>').join('');
 }
 async function loadOptions(){
  const db=api().supabase,org=api().org(),$=api().$;
  const facility=$('analyticsFacility'),department=$('analyticsDepartment');
  if(!db||!org||!facility||!department)return;
  const {data:facilities,error}=await db.schema('core').from('facilities').select('id,name').eq('organization_id',org).eq('status','active').order('name');
  if(error)throw error;
  facility.innerHTML='<option value="">Todas as unidades</option>'+(facilities||[]).map(f=>'<option value="'+esc(f.id)+'">'+esc(f.name)+'</option>').join('');
  const refreshDepartments=async()=>{
   const fid=facility.value;
   let query=db.schema('core').from('departments').select('id,name').eq('organization_id',org).eq('status','active').order('name');
   if(fid)query=query.eq('facility_id',fid);
   const {data,error}=await query;if(error)throw error;
   department.innerHTML='<option value="">Todos os departamentos</option>'+(data||[]).map(d=>'<option value="'+esc(d.id)+'">'+esc(d.name)+'</option>').join('');
  };
  facility.addEventListener('change',()=>{state.facility=facility.value;state.department='';refreshDepartments().then(load).catch(err=>api().toast(err.message||'Falha ao carregar departamentos','error'));});
  await refreshDepartments();
 }
 async function load(){
  const $=api().$,status=$('analyticsStatus');if(state.loading)return;state.loading=true;
  if(status){status.className='notice';status.textContent='A calcular indicadores autorizados…';}
  try{
   const period=$('analyticsPeriod')?.value||state.period;
   const facility=$('analyticsFacility')?.value||'';
   const department=$('analyticsDepartment')?.value||'';
   state.period=period;state.facility=facility;state.department=department;
   const {data,error}=await api().supabase.rpc('get_organization_reporting_analytics',{
    p_organization_id:api().org(),p_period:period,
    p_facility_id:facility||null,p_department_id:department||null
   });
   if(error)throw error;
   state.data=data;paint(data);
   if(status){status.className='notice';status.textContent='Indicadores actualizados com dados agregados da instituição. Gerado em '+new Date(data.generated_at).toLocaleString('pt-AO')+'.';}
  }catch(err){
   state.data=null;
   const msg=String(err?.message||'Falha ao consultar indicadores.');
   if(status){status.className='notice warn';status.textContent=/permission|policy|row-level|rls|denied|not allowed|insufficient/i.test(msg)?'A sua conta não tem a permissão reports.read para consultar este módulo. Solicite acesso ao administrador.':'Não foi possível carregar as análises: '+msg;}
  }finally{state.loading=false;}
 }
 function exportCsv(){
  if(!state.data){api().toast('Não existem dados carregados para exportar.','error');return;}if(state.data.can_export!==true){api().toast('A sua conta não tem a permissão reports.export.','error');return;}
  const d=state.data,t=d.totals||{},rows=[
   ['NOVA HOSPITAL ERP — ANÁLISES E ESTATÍSTICAS'],['Período',d.period],['Início',d.period_start],['Fim',d.period_end],[],
   ['Indicador','Valor'],...Object.entries(t),[],['Capacidade','Valor'],...Object.entries(d.capacity||{}),[],
   ['Data','Novos pacientes','Episódios','Atendimentos','Admissões','Exames','Pedidos manutenção','Tickets Helpdesk'],
   ...(d.series||[]).map(x=>[x.date,x.patients,x.encounters,x.reception_visits,x.admissions,x.diagnostic_orders,x.maintenance_requests,x.helpdesk_tickets])
  ];
  const csv=rows.map(r=>r.map(v=>'"'+String(v??'').replace(/"/g,'""')+'"').join(';')).join('\r\n');
  const blob=new Blob(['\ufeff'+csv],{type:'text/csv;charset=utf-8;'});
  const url=URL.createObjectURL(blob),a=document.createElement('a');a.href=url;a.download='nova-hospital-analises-'+d.period+'.csv';a.click();URL.revokeObjectURL(url);
 }
 function bind(){
  const $=api().$;
  if($('analyticsRefresh'))$('analyticsRefresh').addEventListener('click',load);
  if($('analyticsExport'))$('analyticsExport').addEventListener('click',exportCsv);
  if($('analyticsPeriod'))$('analyticsPeriod').addEventListener('change',load);
  if($('analyticsDepartment'))$('analyticsDepartment').addEventListener('change',()=>{state.department=$('analyticsDepartment').value;load();});
  loadOptions().then(load).catch(err=>{const el=$('analyticsStatus');if(el){el.className='notice warn';el.textContent='Não foi possível preparar os filtros: '+(err.message||'erro desconhecido');}});
 }
 window.NOVA_AnalyticsModule={render,bind,load};
})();