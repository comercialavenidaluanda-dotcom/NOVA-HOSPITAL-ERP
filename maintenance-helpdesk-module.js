(()=>{
'use strict';
const A=window.NOVA_ERP_API;
if(!A)throw new Error('NOVA ERP bridge indisponível.');
const $=A.$,esc=A.esc,toast=A.toast,org=()=>A.org(),db=()=>A.supabase.schema('hospital');
let state={facilities:[],departments:[],assets:[],requests:[],orders:[],tickets:[],activeTab:'maintenance'};
const val=id=>($(id)?.value||'').trim();
const opt=(rows,placeholder,render)=>'<option value="">'+placeholder+'</option>'+rows.map(render).join('');
const date=v=>v?new Date(v).toLocaleString('pt-AO'):'—';
const label=(v)=>String(v||'').replaceAll('_',' ');
function render(){
return A.pageHead('Manutenção e Helpdesk','Gestão de instalações, equipamentos hospitalares, manutenção técnica e assistência informática.')+
'<div class="grid" id="opsKpis">'+A.stat('Pedidos de manutenção','—','Registados')+A.stat('Ordens em aberto','—','Intervenções')+A.stat('Tickets de informática','—','Helpdesk')+A.stat('Tickets por resolver','—','Suporte')+'</div>'+
'<div class="panel"><div class="toolbar"><button class="btn btn-primary" id="opsTabMaintenance" type="button">Manutenção hospitalar</button><button class="btn btn-outline" id="opsTabHelpdesk" type="button">Helpdesk informático</button><button class="btn btn-outline" id="opsRefresh" type="button">Actualizar</button></div></div>'+
'<section id="opsMaintenancePanel"><div class="panel"><h2>Novo pedido de manutenção</h2><p class="small muted">Comunicação de avarias, manutenção preventiva, inspecções e situações de segurança.</p><form id="opsMaintenanceForm"><div class="form-grid"><div class="field"><label>Unidade *</label><select id="opsMFacility" required></select></div><div class="field"><label>Departamento *</label><select id="opsMDepartment" required></select></div><div class="field"><label>Tipo de pedido *</label><select id="opsMType"><option value="breakdown">Avaria / correctiva</option><option value="preventive">Preventiva</option><option value="inspection">Inspecção</option><option value="safety">Segurança</option><option value="other">Outro</option></select></div><div class="field"><label>Prioridade</label><select id="opsMPriority"><option value="normal">Normal</option><option value="low">Baixa</option><option value="high">Alta</option><option value="critical">Crítica</option></select></div><div class="field wide"><label>Bem patrimonial associado (opcional)</label><select id="opsMAsset"><option value="">Sem associação patrimonial</option></select><p class="small muted">Seleccione o bem do inventário geral, quando aplicável. Equipamentos clínicos mantêm também o seu registo técnico especializado.</p></div><div class="field wide"><label>Equipamento / local</label><input id="opsMLocation" maxlength="180" placeholder="Ex.: Gerador, bloco operatório, ar condicionado..."></div><div class="field wide"><label>Assunto *</label><input id="opsMTitle" required minlength="3" maxlength="180"></div><div class="field wide"><label>Descrição *</label><textarea id="opsMDescription" required minlength="3" maxlength="5000" rows="3"></textarea></div></div><button class="btn btn-primary">Submeter pedido</button></form></div><div class="panel"><div class="panel-head"><h2>Pedidos de manutenção</h2><span class="small muted">Histórico e estado dos pedidos</span></div><div id="opsMaintenanceList"><div class="empty">A carregar pedidos…</div></div></div><div class="panel"><h2>Ordens de trabalho</h2><div id="opsWorkOrders"><div class="empty">A carregar ordens…</div></div></div></section>'+
'<section id="opsHelpdeskPanel" class="hidden"><div class="panel"><h2>Novo pedido de assistência informática</h2><p class="small muted">Suporte ao ERP, computadores, impressoras, rede, acessos e incidentes de segurança informática.</p><form id="opsHelpdeskForm"><div class="form-grid"><div class="field"><label>Unidade *</label><select id="opsHFacility" required></select></div><div class="field"><label>Departamento *</label><select id="opsHDepartment" required></select></div><div class="field"><label>Categoria *</label><select id="opsHCategory"><option value="erp">NOVA HOSPITAL ERP</option><option value="hardware">Computador / equipamento</option><option value="software">Software</option><option value="network">Rede / Internet</option><option value="printing">Impressora</option><option value="account_access">Acesso / conta</option><option value="security_incident">Incidente de segurança</option><option value="other">Outro</option></select></div><div class="field"><label>Impacto</label><select id="opsHImpact"><option value="medium">Médio</option><option value="low">Baixo</option><option value="high">Alto</option></select></div><div class="field"><label>Urgência</label><select id="opsHUrgency"><option value="medium">Média</option><option value="low">Baixa</option><option value="high">Alta</option></select></div><div class="field"><label>Prioridade</label><select id="opsHPriority"><option value="normal">Normal</option><option value="low">Baixa</option><option value="high">Alta</option><option value="critical">Crítica</option></select></div><div class="field wide"><label>Assunto *</label><input id="opsHSubject" required minlength="3" maxlength="180"></div><div class="field wide"><label>Descrição do problema *</label><textarea id="opsHDescription" required minlength="3" maxlength="5000" rows="3"></textarea></div></div><button class="btn btn-primary">Abrir ticket</button></form></div><div class="panel"><div class="panel-head"><h2>Tickets de Helpdesk</h2><span class="small muted">Pedidos e acompanhamento técnico</span></div><div id="opsHelpdeskList"><div class="empty">A carregar tickets…</div></div></div></section>';
}
function fillSelectors(){
const facilities=opt(state.facilities,'Seleccione a unidade',x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>');
['opsMFacility','opsHFacility'].forEach(id=>{if($(id))$(id).innerHTML=facilities;});
const update=(facilityId,departmentId)=>{const f=$(facilityId)?.value;const rows=state.departments.filter(x=>!f||x.facility_id===f);if($(departmentId))$(departmentId).innerHTML=opt(rows,'Seleccione o departamento',x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>');if(facilityId==='opsMFacility'&&$('opsMAsset')){const assets=state.assets.filter(x=>(!f||x.facility_id===f)&&['active','in_maintenance'].includes(x.operational_status));$('opsMAsset').innerHTML=opt(assets,'Sem associação patrimonial',x=>'<option value="'+esc(x.id)+'">'+esc(x.asset_code+' — '+x.asset_name)+'</option>');}};
['opsMFacility','opsHFacility'].forEach((id,i)=>{const el=$(id);if(el&&el.dataset.opsDepartmentBound!=='1'){el.dataset.opsDepartmentBound='1';el.addEventListener('change',()=>update(id,i?'opsHDepartment':'opsMDepartment'));}});
update('opsMFacility','opsMDepartment');update('opsHFacility','opsHDepartment');
}
function renderRequests(){
const host=$('opsMaintenanceList');if(host)host.innerHTML=state.requests.length?'<div class="table-wrap"><table><thead><tr><th>Pedido</th><th>Tipo</th><th>Prioridade</th><th>Estado</th><th>Data</th></tr></thead><tbody>'+state.requests.map(x=>'<tr><td><b>'+esc(x.request_code||'—')+'</b><br>'+esc(x.title)+'</td><td>'+esc(label(x.request_type))+'</td><td>'+esc(label(x.priority))+'</td><td>'+esc(label(x.status))+'</td><td>'+esc(date(x.requested_at))+'</td></tr>').join('')+'</tbody></table></div>':'<div class="empty">Ainda não existem pedidos visíveis para esta conta.</div>';
const orders=$('opsWorkOrders');if(orders)orders.innerHTML=state.orders.length?'<div class="table-wrap"><table><thead><tr><th>Ordem</th><th>Prioridade</th><th>Estado</th><th>Técnico</th><th>Prazo</th></tr></thead><tbody>'+state.orders.map(x=>'<tr><td><b>'+esc(x.order_code||'—')+'</b></td><td>'+esc(label(x.priority))+'</td><td>'+esc(label(x.status))+'</td><td>'+esc(x.assigned_to||'Por atribuir')+'</td><td>'+esc(date(x.due_at))+'</td></tr>').join('')+'</tbody></table></div>':'<div class="empty">Ainda não existem ordens de trabalho visíveis.</div>';
const tickets=$('opsHelpdeskList');if(tickets)tickets.innerHTML=state.tickets.length?'<div class="table-wrap"><table><thead><tr><th>Ticket</th><th>Categoria</th><th>Prioridade</th><th>Estado</th><th>Aberto em</th></tr></thead><tbody>'+state.tickets.map(x=>'<tr><td><b>'+esc(x.ticket_code)+'</b><br>'+esc(x.subject)+'</td><td>'+esc(label(x.category))+'</td><td>'+esc(label(x.priority))+'</td><td>'+esc(label(x.status))+'</td><td>'+esc(date(x.created_at))+'</td></tr>').join('')+'</tbody></table></div>':'<div class="empty">Ainda não existem tickets visíveis para esta conta.</div>';
const k=$('opsKpis');if(k)k.innerHTML=A.stat('Pedidos de manutenção',state.requests.length,'Visíveis para a conta')+A.stat('Ordens em aberto',state.orders.filter(x=>!['completed','validated','cancelled'].includes(x.status)).length,'Intervenções')+A.stat('Tickets de informática',state.tickets.length,'Visíveis para a conta')+A.stat('Tickets por resolver',state.tickets.filter(x=>!['resolved','closed'].includes(x.status)).length,'Suporte');
}
async function safeQuery(p){const r=await p;return r.error?{data:[],error:r.error}:{data:r.data||[],error:null};}
async function load(){
bind();
const [f,d,m,w,t,a]=await Promise.all([
safeQuery(A.supabase.schema('core').from('facilities').select('id,name').eq('organization_id',org()).order('name')),
safeQuery(A.supabase.schema('core').from('departments').select('id,name,facility_id').eq('organization_id',org()).order('name')),
safeQuery(db().from('maintenance_requests').select('*').eq('organization_id',org()).order('requested_at',{ascending:false}).limit(100)),
safeQuery(db().from('maintenance_work_orders').select('*').eq('organization_id',org()).order('created_at',{ascending:false}).limit(100)),
safeQuery(db().from('it_support_tickets').select('*').eq('organization_id',org()).order('created_at',{ascending:false}).limit(100)),
safeQuery(db().from('fixed_assets').select('id,asset_code,asset_name,facility_id,operational_status').eq('organization_id',org()).order('asset_code').limit(1000))
]);
state.facilities=f.data;state.departments=d.data;state.requests=m.data;state.orders=w.data;state.tickets=t.data;state.assets=a.data;
fillSelectors();renderRequests();
const errors=[f,d,m,w,t,a].filter(x=>x.error);
if(errors.length)toast('Algumas listas não puderam ser consultadas. Verifique as permissões da função e da unidade.','error');
}
async function submitMaintenance(e){
e.preventDefault();const b=e.submitter;b.disabled=true;
try{
const payload={organization_id:org(),facility_id:val('opsMFacility'),department_id:val('opsMDepartment'),requester_user_id:A.currentUser.id,request_type:val('opsMType'),title:val('opsMTitle'),description:val('opsMDescription'),priority:val('opsMPriority'),asset_id:val('opsMAsset')||null,location_label:val('opsMLocation')||null};
const {error}=await db().from('maintenance_requests').insert(payload);if(error)throw error;
e.target.reset();fillSelectors();toast('Pedido de manutenção submetido.');await load();
}catch(err){toast(err.message||'Não foi possível submeter o pedido. Confirme as permissões.','error');}finally{b.disabled=false;}
}
async function submitHelpdesk(e){
e.preventDefault();const b=e.submitter;b.disabled=true;
try{
const payload={organization_id:org(),facility_id:val('opsHFacility'),department_id:val('opsHDepartment'),requester_user_id:A.currentUser.id,category:val('opsHCategory'),subject:val('opsHSubject'),description:val('opsHDescription'),impact:val('opsHImpact'),urgency:val('opsHUrgency'),priority:val('opsHPriority')};
const {error}=await db().from('it_support_tickets').insert(payload);if(error)throw error;
e.target.reset();fillSelectors();toast('Ticket de Helpdesk aberto com sucesso.');await load();
}catch(err){toast(err.message||'Não foi possível abrir o ticket. Confirme as permissões.','error');}finally{b.disabled=false;}
}
function bind(){
const once=(id,event,fn)=>{const el=$(id);if(el&&el.dataset.opsBound!=='1'){el.dataset.opsBound='1';el.addEventListener(event,fn);}};
once('opsMaintenanceForm','submit',submitMaintenance);once('opsHelpdeskForm','submit',submitHelpdesk);
once('opsRefresh','click',()=>load().catch(e=>toast(e.message,'error')));
once('opsTabMaintenance','click',()=>{$('opsMaintenancePanel')?.classList.remove('hidden');$('opsHelpdeskPanel')?.classList.add('hidden');});
once('opsTabHelpdesk','click',()=>{$('opsHelpdeskPanel')?.classList.remove('hidden');$('opsMaintenancePanel')?.classList.add('hidden');});
}
window.NOVA_MaintenanceHelpdeskModule={render,load,bind};
})();
