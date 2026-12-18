(()=>{
'use strict';
const A=window.NOVA_ERP_API;
if(!A)throw new Error('NOVA ERP bridge indisponível.');
const $=A.$,esc=A.esc,toast=A.toast,org=()=>A.org(),db=()=>A.supabase.schema('hospital');
let state={facilities:[],departments:[],assets:[],requests:[],orders:[],tickets:[],messages:[],interventions:[],selectedTicket:null,selectedWorkOrder:null,activeTab:'maintenance',delegatedBound:false};
const val=id=>($(id)?.value||'').trim();
const opt=(rows,placeholder,render)=>'<option value="">'+placeholder+'</option>'+rows.map(render).join('');
const date=v=>v?new Date(v).toLocaleString('pt-AO'):'—';
const label=(v)=>String(v||'').replaceAll('_',' ');
function render(){
return A.pageHead('Manutenção e Helpdesk','Gestão de instalações, equipamentos hospitalares, manutenção técnica e assistência informática.')+
'<div class="grid" id="opsKpis">'+A.stat('Pedidos de manutenção','—','Registados')+A.stat('Ordens em aberto','—','Intervenções')+A.stat('Tickets de informática','—','Helpdesk')+A.stat('Tickets por resolver','—','Suporte')+'</div>'+
'<div class="panel"><div class="toolbar"><button class="btn btn-primary" id="opsTabMaintenance" type="button">Manutenção hospitalar</button><button class="btn btn-outline" id="opsTabHelpdesk" type="button">Helpdesk informático</button><button class="btn btn-outline" id="opsRefresh" type="button">Actualizar</button></div></div>'+
'<section id="opsMaintenancePanel"><div class="panel"><h2>Novo pedido de manutenção</h2><p class="small muted">Comunicação de avarias, manutenção preventiva, inspecções e situações de segurança.</p><form id="opsMaintenanceForm"><div class="form-grid"><div class="field"><label>Unidade *</label><select id="opsMFacility" required></select></div><div class="field"><label>Departamento *</label><select id="opsMDepartment" required></select></div><div class="field"><label>Tipo de pedido *</label><select id="opsMType"><option value="breakdown">Avaria / correctiva</option><option value="preventive">Preventiva</option><option value="inspection">Inspecção</option><option value="safety">Segurança</option><option value="other">Outro</option></select></div><div class="field"><label>Prioridade</label><select id="opsMPriority"><option value="normal">Normal</option><option value="low">Baixa</option><option value="high">Alta</option><option value="critical">Crítica</option></select></div><div class="field wide"><label>Bem patrimonial associado (opcional)</label><select id="opsMAsset"><option value="">Sem associação patrimonial</option></select><p class="small muted">Seleccione o bem do inventário geral, quando aplicável. Equipamentos clínicos mantêm também o seu registo técnico especializado.</p></div><div class="field wide"><label>Equipamento / local</label><input id="opsMLocation" maxlength="180" placeholder="Ex.: Gerador, bloco operatório, ar condicionado..."></div><div class="field wide"><label>Assunto *</label><input id="opsMTitle" required minlength="3" maxlength="180"></div><div class="field wide"><label>Descrição *</label><textarea id="opsMDescription" required minlength="3" maxlength="5000" rows="3"></textarea></div></div><button class="btn btn-primary">Submeter pedido</button></form></div><div class="panel"><div class="panel-head"><h2>Pedidos de manutenção</h2><span class="small muted">Histórico e estado dos pedidos</span></div><div id="opsMaintenanceList"><div class="empty">A carregar pedidos…</div></div></div><div class="panel"><h2>Ordens de trabalho</h2><div id="opsWorkOrders"><div class="empty">A carregar ordens…</div></div><div id="opsWorkOrderDetail" class="notice hidden"></div></div></section>'+
'<section id="opsHelpdeskPanel" class="hidden"><div class="panel"><h2>Novo pedido de assistência informática</h2><p class="small muted">Suporte ao ERP, computadores, impressoras, rede, acessos e incidentes de segurança informática.</p><form id="opsHelpdeskForm"><div class="form-grid"><div class="field"><label>Unidade *</label><select id="opsHFacility" required></select></div><div class="field"><label>Departamento *</label><select id="opsHDepartment" required></select></div><div class="field"><label>Categoria *</label><select id="opsHCategory"><option value="erp">NOVA HOSPITAL ERP</option><option value="hardware">Computador / equipamento</option><option value="software">Software</option><option value="network">Rede / Internet</option><option value="printing">Impressora</option><option value="account_access">Acesso / conta</option><option value="security_incident">Incidente de segurança</option><option value="other">Outro</option></select></div><div class="field"><label>Impacto</label><select id="opsHImpact"><option value="medium">Médio</option><option value="low">Baixo</option><option value="high">Alto</option></select></div><div class="field"><label>Urgência</label><select id="opsHUrgency"><option value="medium">Média</option><option value="low">Baixa</option><option value="high">Alta</option></select></div><div class="field"><label>Prioridade</label><select id="opsHPriority"><option value="normal">Normal</option><option value="low">Baixa</option><option value="high">Alta</option><option value="critical">Crítica</option></select></div><div class="field wide"><label>Assunto *</label><input id="opsHSubject" required minlength="3" maxlength="180"></div><div class="field wide"><label>Descrição do problema *</label><textarea id="opsHDescription" required minlength="3" maxlength="5000" rows="3"></textarea></div></div><button class="btn btn-primary">Abrir ticket</button></form></div><div class="panel"><div class="panel-head"><h2>Tickets de Helpdesk</h2><span class="small muted">Pedidos e acompanhamento técnico</span></div><div id="opsHelpdeskList"><div class="empty">A carregar tickets…</div></div><div id="opsTicketDetail" class="notice hidden"></div></div></section>';
}
function fillSelectors(){
const facilities=opt(state.facilities,'Seleccione a unidade',x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>');
['opsMFacility','opsHFacility'].forEach(id=>{if($(id))$(id).innerHTML=facilities;});
const update=(facilityId,departmentId)=>{const f=$(facilityId)?.value;const rows=state.departments.filter(x=>!f||x.facility_id===f);if($(departmentId))$(departmentId).innerHTML=opt(rows,'Seleccione o departamento',x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>');if(facilityId==='opsMFacility'&&$('opsMAsset')){const assets=state.assets.filter(x=>(!f||x.facility_id===f)&&['active','in_maintenance'].includes(x.operational_status));$('opsMAsset').innerHTML=opt(assets,'Sem associação patrimonial',x=>'<option value="'+esc(x.id)+'">'+esc(x.asset_code+' — '+x.asset_name)+'</option>');}};
['opsMFacility','opsHFacility'].forEach((id,i)=>{const el=$(id);if(el&&el.dataset.opsDepartmentBound!=='1'){el.dataset.opsDepartmentBound='1';el.addEventListener('change',()=>update(id,i?'opsHDepartment':'opsMDepartment'));}});
update('opsMFacility','opsMDepartment');update('opsHFacility','opsHDepartment');
}
function renderRequests(){
const host=$('opsMaintenanceList');if(host)host.innerHTML=state.requests.length?'<div class="table-wrap"><table><thead><tr><th>Pedido</th><th>Tipo</th><th>Prioridade</th><th>Estado</th><th>Data</th><th>Acção</th></tr></thead><tbody>'+state.requests.map(x=>'<tr><td><b>'+esc(x.request_code||'—')+'</b><br>'+esc(x.title)+'</td><td>'+esc(label(x.request_type))+'</td><td>'+esc(label(x.priority))+'</td><td>'+esc(label(x.status))+'</td><td>'+esc(date(x.requested_at))+'</td><td>'+(['submitted','triage'].includes(x.status)?'<button class="btn btn-outline small" data-ops-action="convert-request" data-id="'+esc(x.id)+'">Criar ordem</button>':'—')+'</td></tr>').join('')+'</tbody></table></div>':'<div class="empty">Ainda não existem pedidos visíveis para esta conta.</div>';
const orders=$('opsWorkOrders');if(orders)orders.innerHTML=state.orders.length?'<div class="table-wrap"><table><thead><tr><th>Ordem</th><th>Prioridade</th><th>Estado</th><th>Técnico</th><th>Prazo</th><th>Acções</th></tr></thead><tbody>'+state.orders.map(x=>'<tr><td><b>'+esc(x.order_code||'—')+'</b></td><td>'+esc(label(x.priority))+'</td><td>'+esc(label(x.status))+'</td><td>'+esc(x.assigned_to===A.currentUser?.id?'A mim':x.assigned_to?'Atribuído':'Por atribuir')+'</td><td>'+esc(date(x.due_at))+'</td><td><div class="toolbar">'+(!x.assigned_to&&!['completed','validated','cancelled'].includes(x.status)?'<button class="btn btn-outline small" data-ops-action="assign-order" data-id="'+esc(x.id)+'">Atribuir a mim</button>':'')+(x.status==='assigned'&&x.assigned_to===A.currentUser?.id?'<button class="btn btn-outline small" data-ops-action="start-order" data-id="'+esc(x.id)+'">Iniciar</button>':'')+(x.status==='waiting_parts'&&x.assigned_to===A.currentUser?.id?'<button class="btn btn-outline small" data-ops-action="resume-order" data-id="'+esc(x.id)+'">Retomar</button>':'')+(['in_progress','waiting_parts'].includes(x.status)&&x.assigned_to===A.currentUser?.id?'<button class="btn btn-outline small" data-ops-action="complete-order" data-id="'+esc(x.id)+'">Concluir</button>':'')+(x.status==='completed'&&x.assigned_to!==A.currentUser?.id&&x.created_by!==A.currentUser?.id?'<button class="btn btn-primary small" data-ops-action="validate-order" data-id="'+esc(x.id)+'">Validar</button>':(x.status==='completed'?'<span class="small muted">Aguarda validação independente</span>':''))+'<button class="btn btn-outline small" data-ops-action="open-order" data-id="'+esc(x.id)+'">Intervenções</button></div></td></tr>').join('')+'</tbody></table></div>':'<div class="empty">Ainda não existem ordens de trabalho visíveis.</div>';
const tickets=$('opsHelpdeskList');if(tickets)tickets.innerHTML=state.tickets.length?'<div class="table-wrap"><table><thead><tr><th>Ticket</th><th>Categoria</th><th>Prioridade</th><th>Estado</th><th>Aberto em</th><th>Acção</th></tr></thead><tbody>'+state.tickets.map(x=>'<tr><td><b>'+esc(x.ticket_code)+'</b><br>'+esc(x.subject)+'</td><td>'+esc(label(x.category))+'</td><td>'+esc(label(x.priority))+'</td><td>'+esc(label(x.status))+'</td><td>'+esc(date(x.created_at))+'</td><td><button class="btn btn-outline small" data-ops-action="open-ticket" data-id="'+esc(x.id)+'">Acompanhar</button></td></tr>').join('')+'</tbody></table></div>':'<div class="empty">Ainda não existem tickets visíveis para esta conta.</div>';
const k=$('opsKpis');if(k)k.innerHTML=A.stat('Pedidos de manutenção',state.requests.length,'Visíveis para a conta')+A.stat('Ordens em aberto',state.orders.filter(x=>!['completed','validated','cancelled'].includes(x.status)).length,'Intervenções')+A.stat('Tickets de informática',state.tickets.length,'Visíveis para a conta')+A.stat('Tickets por resolver',state.tickets.filter(x=>!['resolved','closed'].includes(x.status)).length,'Suporte');
if(state.selectedWorkOrder&&state.orders.some(x=>x.id===state.selectedWorkOrder))renderWorkOrderDetail().catch(e=>toast(e.message||'Não foi possível carregar intervenções.','error'));
if(state.selectedTicket&&state.tickets.some(x=>x.id===state.selectedTicket))loadTicketDetail().catch(e=>toast(e.message||'Não foi possível abrir o ticket.','error'));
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
const errors=[['unidades',f],['departamentos',d],['pedidos de manutenção',m],['ordens de trabalho',w],['tickets Helpdesk',t],['património',a]].filter(([,x])=>x.error);
if(errors.length)toast('Falha ao carregar '+errors.map(([name,x])=>name+': '+(x.error.message||'erro de acesso')).join(' | '),'error');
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
async function convertRequest(id){
const {data,error}=await db().rpc('convert_maintenance_request_to_work_order',{p_request_id:id,p_due_at:null});
if(error)throw error;toast('Ordem de trabalho criada.');await load();
}
async function updateWorkOrder(id,values){
const {error}=await db().from('maintenance_work_orders').update(values).eq('id',id).eq('organization_id',org());
if(error)throw error;toast('Ordem de trabalho actualizada.');await load();
}
async function renderWorkOrderDetail(){
const host=$('opsWorkOrderDetail'),order=state.orders.find(x=>x.id===state.selectedWorkOrder);if(!host||!order)return;
host.classList.remove('hidden');
const {data,error}=await db().from('maintenance_interventions').select('id,performed_by,work_summary,minutes_spent,materials_notes,outcome,created_at').eq('organization_id',org()).eq('work_order_id',order.id).order('created_at',{ascending:false});
if(error)throw error;state.interventions=data||[];
host.innerHTML='<div class="panel-head"><div><h3>Intervenções · '+esc(order.order_code)+'</h3><p class="small muted">Histórico técnico da ordem de trabalho.</p></div><button class="btn btn-outline small" data-ops-action="close-order-detail">Fechar</button></div>'+
(state.interventions.length?'<div class="stack">'+state.interventions.map(x=>'<div class="notice"><div class="small muted">'+esc(date(x.created_at))+'</div><p>'+esc(x.work_summary)+'</p><p class="small muted">'+esc(x.minutes_spent||'—')+' min · '+esc(label(x.outcome||'sem resultado'))+' · '+esc(x.materials_notes||'Sem materiais registados')+'</p></div>').join('')+'</div>':'<p class="small muted">Ainda não existem intervenções registadas.</p>')+
(order.assigned_to===A.currentUser?.id&&['in_progress','waiting_parts'].includes(order.status)?'<form id="opsInterventionForm" data-order-id="'+esc(order.id)+'"><div class="field"><label>Trabalho realizado *</label><textarea name="work_summary" required minlength="3" maxlength="5000" rows="3"></textarea></div><div class="form-grid"><div class="field"><label>Tempo gasto (minutos)</label><input name="minutes_spent" type="number" min="1"></div><div class="field"><label>Resultado</label><select name="outcome"><option value="resolved">Resolvido</option><option value="in_progress">Em curso</option><option value="needs_parts">Aguarda peças</option><option value="escalated">Requer escalonamento</option></select></div></div><div class="field"><label>Materiais / observações</label><textarea name="materials_notes" rows="2" maxlength="3000"></textarea></div><button class="btn btn-primary">Registar intervenção</button></form>':'<p class="small muted">A ordem não está em execução; não é possível registar novas intervenções neste estado.</p>');
}
async function saveIntervention(form){
const orderId=form.dataset.orderId,order=state.orders.find(x=>x.id===orderId),fd=new FormData(form);if(!order)throw new Error('Ordem de trabalho não encontrada.');if(order.assigned_to!==A.currentUser?.id||!['in_progress','waiting_parts'].includes(order.status))throw new Error('Só o técnico atribuído pode registar intervenções numa ordem em execução.');
const payload={organization_id:org(),facility_id:order.facility_id,work_order_id:orderId,performed_by:A.currentUser.id,work_summary:String(fd.get('work_summary')||'').trim(),minutes_spent:fd.get('minutes_spent')?Number(fd.get('minutes_spent')):null,materials_notes:String(fd.get('materials_notes')||'').trim()||null,outcome:fd.get('outcome')};
const {error}=await db().from('maintenance_interventions').insert(payload);if(error)throw error;if(payload.outcome==='needs_parts'&&order.status==='in_progress'){const statusUpdate=await db().from('maintenance_work_orders').update({status:'waiting_parts'}).eq('id',orderId).eq('organization_id',org());if(statusUpdate.error)throw statusUpdate.error;}toast('Intervenção registada no histórico.');await load();await renderWorkOrderDetail();
}
async function loadTicketDetail(){
const host=$('opsTicketDetail'),ticket=state.tickets.find(x=>x.id===state.selectedTicket);if(!host||!ticket)return;host.classList.remove('hidden');const isRequester=ticket.requester_user_id===A.currentUser?.id;
const {data,error}=await db().from('it_support_messages').select('id,author_user_id,visibility,message,created_at').eq('organization_id',org()).eq('ticket_id',ticket.id).order('created_at');
if(error)throw error;state.messages=data||[];
host.innerHTML='<div class="panel-head"><div><h3>'+esc(ticket.ticket_code)+' · '+esc(ticket.subject)+'</h3><p class="small muted">'+esc(label(ticket.category))+' · '+esc(label(ticket.status))+' · '+esc(label(ticket.priority))+'</p></div><button class="btn btn-outline small" data-ops-action="close-ticket-detail">Fechar</button></div>'+
(state.messages.length?'<div class="stack">'+state.messages.map(x=>'<div class="notice"><div class="small muted">'+(x.author_user_id===A.currentUser?.id?'Eu':'Suporte / Colaborador')+' · '+(x.visibility==='internal'?'Nota interna':'Mensagem ao solicitante')+' · '+esc(date(x.created_at))+'</div><p>'+esc(x.message)+'</p></div>').join('')+'</div>':'<p class="small muted">Ainda não existem mensagens.</p>')+
'<form id="opsTicketMessageForm" data-ticket-id="'+esc(ticket.id)+'"><div class="field"><label>Mensagem</label><textarea name="message" required maxlength="8000" rows="3"></textarea></div><button class="btn btn-primary">Enviar resposta</button></form>'+
'<div class="toolbar">'+(!isRequester&&['new','triage','reopened','assigned'].includes(ticket.status)&&ticket.assigned_to!==A.currentUser?.id?'<button class="btn btn-outline small" data-ops-action="take-ticket" data-id="'+esc(ticket.id)+'">Atribuir a mim</button>':'')+(!isRequester&&['assigned','in_progress','waiting_user','waiting_vendor'].includes(ticket.status)?'<button class="btn btn-outline small" data-ops-action="resolve-ticket" data-id="'+esc(ticket.id)+'">Marcar resolvido</button>':'')+(!isRequester&&ticket.status==='resolved'?'<button class="btn btn-outline small" data-ops-action="close-ticket" data-id="'+esc(ticket.id)+'">Fechar ticket</button>':'')+(!isRequester&&ticket.status==='closed'?'<button class="btn btn-outline small" data-ops-action="reopen-ticket" data-id="'+esc(ticket.id)+'">Reabrir ticket</button>':'')+'</div>';
}
async function saveTicketMessage(form){
const fd=new FormData(form),ticketId=form.dataset.ticketId,ticket=state.tickets.find(x=>x.id===ticketId),message=String(fd.get('message')||'').trim();
if(!ticket)throw new Error('Ticket não encontrado.');if(ticket.status==='closed')throw new Error('O ticket está fechado. Reabra-o antes de enviar uma mensagem.');if(!message)throw new Error('Escreva uma mensagem.');
const {error}=await db().from('it_support_messages').insert({organization_id:org(),facility_id:ticket?.facility_id,ticket_id:ticketId,author_user_id:A.currentUser.id,visibility:'requester',message});
if(error)throw error;toast('Resposta enviada.');await loadTicketDetail();
}
async function updateTicket(id,values){
const {error}=await db().from('it_support_tickets').update(values).eq('id',id).eq('organization_id',org());
if(error)throw error;toast('Ticket actualizado.');await load();
}
function bind(){
const once=(id,event,fn)=>{const el=$(id);if(el&&el.dataset.opsBound!=='1'){el.dataset.opsBound='1';el.addEventListener(event,fn);}};
once('opsMaintenanceForm','submit',submitMaintenance);once('opsHelpdeskForm','submit',submitHelpdesk);
once('opsRefresh','click',()=>load().catch(e=>toast(e.message,'error')));
once('opsTabMaintenance','click',()=>{$('opsMaintenancePanel')?.classList.remove('hidden');$('opsHelpdeskPanel')?.classList.add('hidden');});
once('opsTabHelpdesk','click',()=>{$('opsHelpdeskPanel')?.classList.remove('hidden');$('opsMaintenancePanel')?.classList.add('hidden');});
if(!state.delegatedBound){state.delegatedBound=true;
document.addEventListener('click',e=>{const b=e.target.closest('[data-ops-action]');if(!b)return;const id=b.dataset.id,action=b.dataset.opsAction;const run=async()=>{
if(action==='convert-request')return convertRequest(id);
if(action==='assign-order')return updateWorkOrder(id,{assigned_to:A.currentUser.id,status:'assigned'});
if(action==='start-order'){const order=state.orders.find(x=>x.id===id);if(!order||order.assigned_to!==A.currentUser?.id||order.status!=='assigned')throw new Error('A ordem tem de estar atribuída a si para ser iniciada.');return updateWorkOrder(id,{status:'in_progress',started_at:new Date().toISOString()});}
if(action==='resume-order'){const order=state.orders.find(x=>x.id===id);if(!order||order.assigned_to!==A.currentUser?.id||order.status!=='waiting_parts')throw new Error('Só o técnico atribuído pode retomar esta ordem.');return updateWorkOrder(id,{status:'in_progress'});}
if(action==='complete-order'){const order=state.orders.find(x=>x.id===id);if(!order||order.assigned_to!==A.currentUser?.id||!['in_progress','waiting_parts'].includes(order.status))throw new Error('Só o técnico atribuído pode concluir esta ordem em execução.');const summary=window.prompt('Descreva a resolução técnica:');if(!summary||summary.trim().length<3)return;return updateWorkOrder(id,{status:'completed',completed_at:new Date().toISOString(),resolution_summary:summary.trim()});}
if(action==='validate-order'){const order=state.orders.find(x=>x.id===id);if(!order||order.status!=='completed')throw new Error('A ordem ainda não está concluída.');if(order.assigned_to===A.currentUser?.id||order.created_by===A.currentUser?.id)throw new Error('A validação deve ser realizada por uma pessoa diferente do executor e do autor.');return updateWorkOrder(id,{status:'validated',validated_by:A.currentUser.id,validated_at:new Date().toISOString()});}
if(action==='open-order'){state.selectedWorkOrder=id;return renderWorkOrderDetail();}
if(action==='close-order-detail'){state.selectedWorkOrder=null;$('opsWorkOrderDetail')?.classList.add('hidden');return;}
if(action==='open-ticket'){state.selectedTicket=id;return loadTicketDetail();}
if(action==='close-ticket-detail'){state.selectedTicket=null;$('opsTicketDetail')?.classList.add('hidden');return;}
if(action==='take-ticket')return updateTicket(id,{assigned_to:A.currentUser.id,assigned_at:new Date().toISOString(),status:'assigned'});
if(action==='resolve-ticket')return updateTicket(id,{status:'resolved',resolved_at:new Date().toISOString()});
if(action==='close-ticket')return updateTicket(id,{status:'closed',closed_at:new Date().toISOString()});
if(action==='reopen-ticket')return updateTicket(id,{status:'reopened',closed_at:null,resolved_at:null});
};run().catch(err=>toast(err.message||'Operação não autorizada ou indisponível.','error'));});
document.addEventListener('submit',e=>{if(e.target?.id==='opsInterventionForm'){e.preventDefault();saveIntervention(e.target).catch(err=>toast(err.message||'Não foi possível registar a intervenção.','error'));}if(e.target?.id==='opsTicketMessageForm'){e.preventDefault();saveTicketMessage(e.target).catch(err=>toast(err.message||'Não foi possível enviar a resposta.','error'));}});
}
}
window.NOVA_MaintenanceHelpdeskModule={render,load,bind};
})();
