/* NOVA HOSPITAL ERP — Painel Administrativo Nacional (OT-031)
 * Dados agregados e sem identificação de utentes. O backend deve aplicar
 * autorização nacional explícita, RLS/tenancy e agregação no servidor.
 */
(()=> {
'use strict';
const A=window.NOVA_ERP_API;
if(!A)throw new Error('Ponte NOVA ERP indisponível.');
const $=A.$,esc=A.esc;
let snapshot=null,busy=false;
const fmt=n=>new Intl.NumberFormat('pt-AO',{maximumFractionDigits:1}).format(Number(n)||0);
const pct=n=>n==null?'—':fmt(n)+'%';
function render(){
 return A.pageHead('Painel Administrativo Nacional','Visão agregada da rede de saúde · províncias, municípios, unidades e indicadores nacionais.')+
 '<div class="notice warn">Acesso reservado à Administração Nacional de Saúde. A consulta só será apresentada quando o serviço central confirmar a permissão nacional; não utiliza dados clínicos identificáveis.</div>'+
 '<section class="panel"><div class="panel-head"><div><h2>Indicadores nacionais</h2><p class="small muted">Agregados consolidados pelo serviço central autorizado.</p></div><div class="toolbar"><select id="naPeriod" aria-label="Período"><option value="30d">Últimos 30 dias</option><option value="90d">Últimos 90 dias</option><option value="12m">Últimos 12 meses</option></select><button class="btn btn-primary" id="naRefresh" type="button">Actualizar dados</button></div></div><div id="naStatus" class="notice">A validar autorização e disponibilidade dos dados nacionais…</div><div id="naKpis" class="grid"></div></section>'+
 '<section class="panel"><div class="panel-head"><div><h2>Distribuição provincial</h2><p class="small muted">Comparação de cobertura e actividade por província.</p></div></div><div id="naProvinces" class="table-wrap"><div class="empty">Aguardando dados autorizados.</div></div></section>'+
 '<section class="panel"><div class="panel-head"><div><h2>Rede de unidades sanitárias</h2><p class="small muted">Estado operacional e indicadores agregados, sem exposição de dados pessoais.</p></div></div><div id="naFacilities" class="table-wrap"><div class="empty">Aguardando dados autorizados.</div></div></section>'+
 '<section class="panel"><h2>Alertas de cobertura e capacidade</h2><div id="naAlerts"><div class="empty">Aguardando análise nacional.</div></div></section>'+
 '<section class="panel"><h2>Âmbito e qualidade dos dados</h2><ul id="naNotes" class="small muted"><li>Os indicadores dependem da sincronização das instituições e da autorização nacional.</li></ul></section>';
}
function table(host,heads,rows,empty){
 const el=$(host);if(!el)return;
 el.innerHTML=rows.length?'<table><thead><tr>'+heads.map(x=>'<th>'+x+'</th>').join('')+'</tr></thead><tbody>'+rows.join('')+'</tbody></table>':'<div class="empty">'+empty+'</div>';
}
function paint(d){
 snapshot=d||{};const t=snapshot.totals||{};
 $('naKpis').innerHTML=[
 ['Instituições',fmt(t.institutions)],['Unidades sanitárias',fmt(t.facilities)],['Províncias abrangidas',fmt(t.provinces)],['Utentes (agregado)',fmt(t.patients)],['Episódios assistenciais',fmt(t.encounters)],['Internamentos activos',fmt(t.active_admissions)],['Ocupação de camas',pct(t.occupancy_rate)],['Unidades sem sincronização',fmt(t.facilities_without_sync)]
 ].map(x=>A.stat(x[0],x[1],'Consolidação nacional')).join('');
 const ps=Array.isArray(d.provinces)?d.provinces:[];
 table('naProvinces',['Província','Instituições','Unidades','Utentes','Episódios','Ocupação','Alertas'],ps.map(x=>'<tr><td><b>'+esc(x.province_name||x.province||'—')+'</b></td><td>'+fmt(x.institutions)+'</td><td>'+fmt(x.facilities)+'</td><td>'+fmt(x.patients)+'</td><td>'+fmt(x.encounters)+'</td><td>'+pct(x.occupancy_rate)+'</td><td>'+fmt(x.alerts_count)+'</td></tr>'),'Sem dados provinciais disponíveis.');
 const fs=Array.isArray(d.facilities)?d.facilities:[];
 table('naFacilities',['Unidade sanitária','Província','Município','Tipo','Estado de sincronização','Última sincronização'],fs.map(x=>'<tr><td><b>'+esc(x.facility_name||x.name||'—')+'</b></td><td>'+esc(x.province_name||'—')+'</td><td>'+esc(x.municipality_name||'—')+'</td><td>'+esc(x.facility_type||'—')+'</td><td><span class="status '+(x.sync_status==='healthy'?'':'warn')+'">'+esc(x.sync_status||'Por validar')+'</span></td><td>'+esc(x.last_sync_at?new Date(x.last_sync_at).toLocaleString('pt-PT'):'—')+'</td></tr>'),'Sem unidades disponíveis para esta conta.');
 const alerts=Array.isArray(d.alerts)?d.alerts:[];
 $('naAlerts').innerHTML=alerts.length?alerts.map(x=>'<div class="notice '+(x.severity==='high'?'error':x.severity==='medium'?'warn':'')+'"><b>'+esc(x.title||'Alerta operacional')+'</b><div>'+esc(x.description||'')+'</div><small>'+esc(x.province_name||'Âmbito nacional')+'</small></div>').join(''):'<div class="notice">Não foram devolvidos alertas operacionais pelo serviço nacional.</div>';
 $('naNotes').innerHTML=(Array.isArray(d.scope_notes)?d.scope_notes:[]).map(x=>'<li>'+esc(x)+'</li>').join('')||'<li>Indicadores agregados; não são apresentados nomes, BI, contactos ou processos clínicos individuais.</li>';
 $('naStatus').className='notice';$('naStatus').textContent='Dados nacionais recebidos. Actualização: '+(d.generated_at?new Date(d.generated_at).toLocaleString('pt-PT'):'data não indicada')+'.';
}
async function load(){
 if(busy)return;busy=true;
 const status=$('naStatus');if(status){status.className='notice';status.textContent='A validar acesso nacional e a consolidar indicadores…';}
 try{
  const {data,error}=await A.supabase.schema('core').rpc('api_national_admin_overview',{p_period:$('naPeriod')?.value||'30d'});
  if(error)throw error;
  if(!data||data.permissions?.can_view!==true)throw new Error('NATIONAL_ADMIN_REQUIRED');
  paint(data);
 }catch(err){
  const denied=/NATIONAL_ADMIN_REQUIRED|permission|42501|not allowed|unauthor/i.test(String(err?.message||err));
  if(status){status.className='notice warn';status.textContent=denied?'A conta não tem autorização nacional ou o serviço central ainda não está disponível. O painel mantém-se fechado para impedir acesso transversal indevido.':'Não foi possível carregar o painel nacional: '+String(err?.message||'erro de ligação');}
  ['naKpis','naProvinces','naFacilities','naAlerts'].forEach(id=>{if($(id))$(id).innerHTML='<div class="empty">Dados indisponíveis até à validação do serviço nacional.</div>';});
 }finally{busy=false;}
}
function bind(){if($('naRefresh'))$('naRefresh').addEventListener('click',load);if($('naPeriod'))$('naPeriod').addEventListener('change',load);}
window.NOVA_NationalAdminModule={render,bind,load};
})();
