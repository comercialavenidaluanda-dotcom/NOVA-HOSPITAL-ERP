(()=> {
'use strict';
const A=window.NOVA_ERP_API;
if(!A)throw new Error('NOVA ERP bridge indisponível.');
const $=A.$,esc=A.esc,toast=A.toast,org=()=>A.org();
let data=null,facilities=[],departments=[];
const fmt=n=>new Intl.NumberFormat('pt-AO',{maximumFractionDigits:2}).format(Number(n)||0);
const labels={new_patients:'Novos utentes',encounters:'Episódios clínicos',reception_visits:'Atendimentos na recepção',admissions:'Admissões',active_admissions:'Internamentos activos',diagnostic_orders:'Pedidos de diagnóstico',invoices_issued:'Facturas emitidas',invoiced_amount:'Valor facturado',payments_count:'Pagamentos recebidos',payments_received:'Montante recebido'};
function render(){
return A.pageHead('Análises e Estatísticas','Indicadores clínicos, hospitalares, financeiros e desempenho operacional da instituição.')+
'<div class="panel"><div class="toolbar"><div class="field"><label>Período</label><select id="anPeriod"><option value="7d">Últimos 7 dias</option><option value="30d" selected>Últimos 30 dias</option><option value="6m">Últimos 6 meses</option><option value="12m">Últimos 12 meses</option></select></div><div class="field"><label>Unidade</label><select id="anFacility"><option value="">Todas as unidades</option></select></div><div class="field"><label>Departamento</label><select id="anDepartment"><option value="">Todos os departamentos</option></select></div><button class="btn btn-primary" id="anRefresh" type="button">Gerar análise</button><button class="btn btn-outline" id="anExport" type="button" disabled>Exportar CSV</button></div><p class="small muted">Dados agregados, sujeitos às permissões da instituição. Os gráficos e indicadores são calculados a partir dos registos reais disponíveis.</p></div>'+
'<div id="anStatus" class="notice">Seleccione o período e gere a análise.</div><div id="anKpis" class="grid"></div>'+
'<div class="panel"><div class="panel-head"><div><h2>Evolução da actividade</h2><p class="small muted">Evolução temporal dos principais indicadores assistenciais.</p></div></div><div id="anTrendChart"><div class="empty">Aguardando dados da análise.</div></div></div>'+
'<div class="panel"><div class="panel-head"><div><h2>Capacidade de internamento</h2><p class="small muted">Distribuição actual das camas por estado.</p></div></div><div id="anCapacityChart"><div class="empty">Aguardando dados da análise.</div></div><div id="anCapacity"></div></div>'+
'<div class="panel"><h2>Série temporal detalhada</h2><div id="anSeries" class="table-wrap"><div class="empty">Sem dados carregados.</div></div></div>'+
'<div class="panel"><h2>Notas de interpretação</h2><ul id="anNotes" class="small muted"><li>Os indicadores dependem dos registos existentes e das permissões da instituição.</li></ul></div>';
}
function trendChart(rows){
const host=$('anTrendChart');if(!host)return;
if(!rows.length){host.innerHTML='<div class="empty">Não existem registos para representar graficamente neste período.</div>';return;}
const series=[['Utentes','patients','#2563eb'],['Episódios','encounters','#0f9d78'],['Recepção','reception_visits','#d97706'],['Admissões','admissions','#8b5cf6'],['Diagnósticos','diagnostic_orders','#0891b2']];
const width=960,height=330,left=58,right=24,top=22,bottom=54,plotW=width-left-right,plotH=height-top-bottom;
const max=Math.max(1,...rows.flatMap(r=>series.map(s=>Number(r[s[1]])||0)));
const x=i=>left+(rows.length===1?plotW/2:i*plotW/(rows.length-1));
const y=v=>top+plotH-(Number(v)||0)/max*plotH;
const grid=[0,.25,.5,.75,1].map(p=>{const yy=top+plotH-p*plotH;return '<line x1="'+left+'" y1="'+yy+'" x2="'+(width-right)+'" y2="'+yy+'" stroke="#dbe3ec" stroke-dasharray="4 5"/><text x="'+(left-10)+'" y="'+(yy+4)+'" text-anchor="end" fill="currentColor" font-size="11">'+fmt(max*p)+'</text>';}).join('');
const paths=series.map(s=>{const d=rows.map((r,i)=>(i?'L':'M')+x(i).toFixed(1)+' '+y(r[s[1]]).toFixed(1)).join(' ');const dots=rows.map((r,i)=>'<circle cx="'+x(i).toFixed(1)+'" cy="'+y(r[s[1]]).toFixed(1)+'" r="3.2" fill="'+s[2]+'"><title>'+esc(r.label||r.date)+' · '+s[0]+': '+fmt(r[s[1]])+'</title></circle>').join('');return '<path d="'+d+'" fill="none" stroke="'+s[2]+'" stroke-width="2.7" stroke-linecap="round" stroke-linejoin="round"/>'+dots;}).join('');
const labelIndexes=[...new Set([0,Math.floor((rows.length-1)/4),Math.floor((rows.length-1)/2),Math.floor(3*(rows.length-1)/4),rows.length-1])];
const xLabels=labelIndexes.map(i=>'<text x="'+x(i)+'" y="'+(height-18)+'" text-anchor="middle" fill="currentColor" font-size="11">'+esc(rows[i].label||rows[i].date||'')+'</text>').join('');
const legend=series.map(s=>'<span style="display:inline-flex;align-items:center;gap:6px;margin:4px 14px 4px 0;font-size:12px"><i style="width:18px;height:3px;background:'+s[2]+';display:inline-block;border-radius:3px"></i>'+s[0]+'</span>').join('');
host.innerHTML='<div style="width:100%;overflow-x:auto"><svg viewBox="0 0 '+width+' '+height+'" role="img" aria-label="Gráfico de evolução da actividade hospitalar" style="display:block;width:100%;min-width:560px;height:auto">'+grid+paths+xLabels+'</svg></div><div style="padding:4px 8px 8px">'+legend+'</div>';
}
function capacityChart(c){
const host=$('anCapacityChart');if(!host)return;
const rows=[['Ocupadas',Number(c.occupied_beds)||0,'#2563eb'],['Disponíveis',Number(c.available_beds)||0,'#0f9d78'],['Reservadas',Number(c.reserved_beds)||0,'#d97706'],['Em limpeza',Number(c.cleaning_beds)||0,'#8b5cf6'],['Indisponíveis',Number(c.unavailable_beds)||0,'#64748b']];
const max=Math.max(1,...rows.map(x=>x[1]));
host.innerHTML='<div style="display:grid;gap:13px;padding:8px 4px">'+rows.map(r=>'<div style="display:grid;grid-template-columns:minmax(105px,150px) 1fr 48px;gap:10px;align-items:center;font-size:13px"><span>'+r[0]+'</span><div style="height:13px;background:var(--line,#e5e7eb);border-radius:8px;overflow:hidden"><div style="height:100%;width:'+(r[1]/max*100)+'%;background:'+r[2]+';border-radius:8px"></div></div><b style="text-align:right">'+fmt(r[1])+'</b></div>').join('')+'</div>';
}
function renderData(d){
data=d;const totals=d.totals||{},k=$('anKpis');
const keys=['new_patients','encounters','reception_visits','admissions','active_admissions','diagnostic_orders','invoices_issued','invoiced_amount','payments_count','payments_received'];
if(k)k.innerHTML=keys.filter(x=>totals[x]!==undefined).map(x=>A.stat(labels[x]||x,fmt(totals[x]),'Período seleccionado')).join('');
const rows=d.series||[];trendChart(rows);
const series=$('anSeries');if(series)series.innerHTML=rows.length?'<table><thead><tr><th>Data</th><th>Utentes</th><th>Episódios</th><th>Recepção</th><th>Admissões</th><th>Diagnósticos</th></tr></thead><tbody>'+rows.map(x=>'<tr><td>'+esc(x.label||x.date)+'</td><td>'+fmt(x.patients)+'</td><td>'+fmt(x.encounters)+'</td><td>'+fmt(x.reception_visits)+'</td><td>'+fmt(x.admissions)+'</td><td>'+fmt(x.diagnostic_orders)+'</td></tr>').join('')+'</tbody></table>':'<div class="empty">Sem dados na série temporal.</div>';
const c=d.capacity||{};capacityChart(c);const cap=$('anCapacity');if(cap)cap.innerHTML='<div class="grid">'+A.stat('Camas ocupadas',fmt(c.occupied_beds),'Estado actual')+A.stat('Camas disponíveis',fmt(c.available_beds),'Estado actual')+A.stat('Reservadas',fmt(c.reserved_beds),'Estado actual')+A.stat('Taxa de ocupação',c.occupancy_rate==null?'—':fmt(c.occupancy_rate)+'%','Camas operacionais')+'</div>';
const notes=$('anNotes');if(notes)notes.innerHTML=(d.scope_notes||[]).map(x=>'<li>'+esc(x)+'</li>').join('');
$('anExport').disabled=!d.can_export;$('anStatus').className='notice';$('anStatus').textContent='Relatório actualizado. Período: '+esc(d.period_start)+' a '+esc(d.period_end)+'. Dados agregados da instituição.';
}
async function loadOptions(){
const [f,d]=await Promise.all([A.supabase.schema('core').from('facilities').select('id,name').eq('organization_id',org()).order('name'),A.supabase.schema('core').from('departments').select('id,name,facility_id').eq('organization_id',org()).order('name')]);
if(f.error)throw f.error;if(d.error)throw d.error;facilities=f.data||[];departments=d.data||[];
$('anFacility').innerHTML='<option value="">Todas as unidades</option>'+facilities.map(x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>').join('');
fillDepartments();if($('anFacility').dataset.anFacilityBound!=='1'){$('anFacility').dataset.anFacilityBound='1';$('anFacility').addEventListener('change',fillDepartments);}
}
function fillDepartments(){const f=$('anFacility').value,rows=departments.filter(x=>!f||x.facility_id===f);$('anDepartment').innerHTML='<option value="">Todos os departamentos</option>'+rows.map(x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>').join('');}
async function load(){
if(!$('anPeriod'))return;bind();if($('anFacility').options.length<=1)await loadOptions();
const status=$('anStatus');status.className='notice';status.textContent='A consultar dados agregados…';$('anExport').disabled=true;
try{const args={p_organization_id:org(),p_period:$('anPeriod').value,p_facility_id:$('anFacility').value||null,p_department_id:$('anDepartment').value||null};const {data:d,error}=await A.supabase.rpc('get_organization_reporting_analytics',args);if(error)throw error;renderData(d);}
catch(err){status.textContent='Não foi possível gerar o relatório: '+(err.message||'permissão ou ligação indisponível');status.className='notice error';throw err;}
}
function exportCsv(){
if(!data?.can_export){toast('A conta não tem permissão para exportar relatórios.','error');return;}
const t=data.totals||{},rows=[['Indicador','Valor'],...Object.entries(t).filter(([k])=>!['maintenance_requests','maintenance_open','work_orders_open','helpdesk_tickets','helpdesk_open'].includes(k)).map(([k,v])=>[labels[k]||k,v]),[],['Data','Utentes','Episódios','Recepção','Admissões','Diagnósticos'],...(data.series||[]).map(x=>[x.date,x.patients,x.encounters,x.reception_visits,x.admissions,x.diagnostic_orders])];
const csv=rows.map(r=>r.map(v=>'"'+String(v??'').replaceAll('"','""')+'"').join(';')).join('\\r\\n');
const blob=new Blob(['\\ufeff'+csv],{type:'text/csv;charset=utf-8'}),url=URL.createObjectURL(blob),a=document.createElement('a');a.href=url;a.download='nova-hospital-estatisticas-'+data.period+'.csv';a.click();URL.revokeObjectURL(url);
}
function bind(){
const once=(id,event,fn)=>{const el=$(id);if(el&&el.dataset.anBound!=='1'){el.dataset.anBound='1';el.addEventListener(event,fn);}};
once('anRefresh','click',()=>load().catch(e=>toast(e.message||'Falha na análise','error')));
once('anPeriod','change',()=>load().catch(()=>{}));
once('anExport','click',exportCsv);
}
window.NOVA_AnalyticsModule={render,load,bind,loadOptions};
})();