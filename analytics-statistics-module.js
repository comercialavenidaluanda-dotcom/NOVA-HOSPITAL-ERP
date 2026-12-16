(()=>{
'use strict';
const A=window.NOVA_ERP_API;
if(!A)throw new Error('NOVA ERP bridge indisponível.');
const $=A.$,esc=A.esc,toast=A.toast,org=()=>A.org();
let data=null,facilities=[],departments=[];
const fmt=n=>new Intl.NumberFormat('pt-AO',{maximumFractionDigits:2}).format(Number(n)||0);
const labels={new_patients:'Novos utentes',encounters:'Episódios clínicos',reception_visits:'Atendimentos na recepção',admissions:'Admissões',active_admissions:'Internamentos activos',diagnostic_orders:'Pedidos de diagnóstico',invoices_issued:'Facturas emitidas',invoiced_amount:'Valor facturado',payments_count:'Pagamentos recebidos',payments_received:'Montante recebido',maintenance_requests:'Pedidos de manutenção',maintenance_open:'Manutenções em aberto',work_orders_open:'Ordens de trabalho abertas',helpdesk_tickets:'Tickets de Helpdesk',helpdesk_open:'Tickets por resolver'};
function render(){
return A.pageHead('Análises e Estatísticas','Indicadores agregados de actividade clínica, hospitalar, financeira, manutenção e suporte técnico.')+
'<div class="panel"><div class="toolbar"><div class="field"><label>Período</label><select id="anPeriod"><option value="7d">Últimos 7 dias</option><option value="30d" selected>Últimos 30 dias</option><option value="6m">Últimos 6 meses</option><option value="12m">Últimos 12 meses</option></select></div><div class="field"><label>Unidade</label><select id="anFacility"><option value="">Todas as unidades</option></select></div><div class="field"><label>Departamento</label><select id="anDepartment"><option value="">Todos os departamentos</option></select></div><button class="btn btn-primary" id="anRefresh" type="button">Gerar análise</button><button class="btn btn-outline" id="anExport" type="button" disabled>Exportar CSV</button></div><p class="small muted">Os relatórios apresentam dados agregados e respeitam as permissões e os filtros da instituição. Não incluem nomes nem identificadores individuais de utentes.</p></div>'+
'<div id="anStatus" class="notice">Seleccione o período e gere a análise.</div><div id="anKpis" class="grid"></div><div class="two-col"><div class="panel"><h2>Manutenção hospitalar</h2><div id="anMaintenance"></div></div><div class="panel"><h2>Helpdesk informático</h2><div id="anHelpdesk"></div></div></div><div class="panel"><h2>Série temporal</h2><div id="anSeries" class="table-wrap"><div class="empty">Sem dados carregados.</div></div></div><div class="panel"><h2>Capacidade de internamento</h2><div id="anCapacity"></div></div><div class="panel"><h2>Notas de interpretação</h2><ul id="anNotes" class="small muted"><li>Os indicadores dependem dos registos existentes e das permissões da instituição.</li></ul></div>';
}
function breakdown(host,rows){
if(!host)return;host.innerHTML=Array.isArray(rows)&&rows.length?'<div class="table-wrap"><table><thead><tr><th>Estado</th><th>Quantidade</th></tr></thead><tbody>'+rows.map(x=>'<tr><td>'+esc(String(x.status||'—').replaceAll('_',' '))+'</td><td>'+fmt(x.count)+'</td></tr>').join('')+'</tbody></table></div>':'<div class="empty">Sem registos no período seleccionado.</div>';
}
function renderData(d){
data=d;const totals=d.totals||{},k=$('anKpis');
const keys=['new_patients','encounters','reception_visits','admissions','active_admissions','diagnostic_orders','invoices_issued','invoiced_amount','payments_count','payments_received','maintenance_requests','maintenance_open','work_orders_open','helpdesk_tickets','helpdesk_open'];
if(k)k.innerHTML=keys.filter(x=>totals[x]!==undefined).map(x=>A.stat(labels[x]||x,fmt(totals[x]),'Período seleccionado')).join('');
breakdown($('anMaintenance'),d.breakdowns?.maintenance);breakdown($('anHelpdesk'),d.breakdowns?.helpdesk);
const series=$('anSeries'),rows=d.series||[];if(series)series.innerHTML=rows.length?'<table><thead><tr><th>Data</th><th>Utentes</th><th>Episódios</th><th>Recepção</th><th>Admissões</th><th>Diagnósticos</th><th>Manutenção</th><th>Helpdesk</th></tr></thead><tbody>'+rows.map(x=>'<tr><td>'+esc(x.label||x.date)+'</td><td>'+fmt(x.patients)+'</td><td>'+fmt(x.encounters)+'</td><td>'+fmt(x.reception_visits)+'</td><td>'+fmt(x.admissions)+'</td><td>'+fmt(x.diagnostic_orders)+'</td><td>'+fmt(x.maintenance_requests)+'</td><td>'+fmt(x.helpdesk_tickets)+'</td></tr>').join('')+'</tbody></table>':'<div class="empty">Sem dados na série temporal.</div>';
const c=d.capacity||{},cap=$('anCapacity');if(cap)cap.innerHTML='<div class="grid">'+A.stat('Camas ocupadas',fmt(c.occupied_beds),'Estado actual')+A.stat('Camas disponíveis',fmt(c.available_beds),'Estado actual')+A.stat('Reservadas',fmt(c.reserved_beds),'Estado actual')+A.stat('Taxa de ocupação',c.occupancy_rate==null?'—':fmt(c.occupancy_rate)+'%','Camas operacionais')+'</div>';
const notes=$('anNotes');if(notes)notes.innerHTML=(d.scope_notes||[]).map(x=>'<li>'+esc(x)+'</li>').join('');
$('anExport').disabled=!d.can_export;
$('anStatus').textContent='Relatório actualizado. Período: '+esc(d.period_start)+' a '+esc(d.period_end)+'. Dados agregados da instituição.';
}
async function loadOptions(){
const [f,d]=await Promise.all([
A.supabase.schema('core').from('facilities').select('id,name').eq('organization_id',org()).order('name'),
A.supabase.schema('core').from('departments').select('id,name,facility_id').eq('organization_id',org()).order('name')
]);if(f.error)throw f.error;if(d.error)throw d.error;facilities=f.data||[];departments=d.data||[];
$('anFacility').innerHTML='<option value="">Todas as unidades</option>'+facilities.map(x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>').join('');
fillDepartments();
if($('anFacility').dataset.anFacilityBound!=='1'){$('anFacility').dataset.anFacilityBound='1';$('anFacility').addEventListener('change',fillDepartments);}
}
function fillDepartments(){const f=$('anFacility').value;const rows=departments.filter(x=>!f||x.facility_id===f);$('anDepartment').innerHTML='<option value="">Todos os departamentos</option>'+rows.map(x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>').join('');}
async function load(){
if(!$('anPeriod'))return;bind();if($('anFacility').options.length<=1)await loadOptions();const status=$('anStatus');status.textContent='A consultar dados agregados…';$('anExport').disabled=true;
try{
const args={p_organization_id:org(),p_period:$('anPeriod').value,p_facility_id:$('anFacility').value||null,p_department_id:$('anDepartment').value||null};
const {data:d,error}=await A.supabase.rpc('get_organization_reporting_analytics',args);if(error)throw error;renderData(d);
}catch(err){status.textContent='Não foi possível gerar o relatório: '+(err.message||'permissão ou ligação indisponível');status.className='notice error';throw err;}
}
function exportCsv(){
if(!data?.can_export){toast('A conta não tem permissão para exportar relatórios.','error');return;}
const t=data.totals||{},rows=[['Indicador','Valor'],...Object.entries(t).map(([k,v])=>[labels[k]||k,v]),[],['Data','Utentes','Episódios','Recepção','Admissões','Diagnósticos','Manutenção','Helpdesk'],...(data.series||[]).map(x=>[x.date,x.patients,x.encounters,x.reception_visits,x.admissions,x.diagnostic_orders,x.maintenance_requests,x.helpdesk_tickets])];
const csv=rows.map(r=>r.map(v=>'"'+String(v??'').replaceAll('"','""')+'"').join(';')).join('\r\n');
const blob=new Blob(['\ufeff'+csv],{type:'text/csv;charset=utf-8'}),url=URL.createObjectURL(blob),a=document.createElement('a');a.href=url;a.download='nova-hospital-analise-'+data.period+'.csv';a.click();URL.revokeObjectURL(url);
}
function bind(){
const once=(id,event,fn)=>{const el=$(id);if(el&&el.dataset.anBound!=='1'){el.dataset.anBound='1';el.addEventListener(event,fn);}};
once('anRefresh','click',()=>load().catch(e=>toast(e.message||'Falha na análise','error')));
once('anPeriod','change',()=>load().catch(()=>{}));once('anExport','click',exportCsv);
}
window.NOVA_AnalyticsModule={render,load,bind,loadOptions};
})();
