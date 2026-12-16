/* NOVA HOSPITAL ERP — OT-014 Manutenção / OT-015 Informática e Helpdesk.
 * Uses the authenticated application client and the existing hospital/core schemas.
 * All access decisions are enforced by Supabase grants and RLS, not by this UI.
 */
(function(){
 'use strict';
 const state={code:null,facilities:[],departments:[],requests:[],orders:[],tickets:[],messages:[],sla:[],selectedTicket:null,loading:false};
 const api=()=>window.NOVA_ERP_API;
 const db=()=>api()?.supabase;
 const org=()=>api()?.org?.();
 const user=()=>api()?.currentUser;
 const hospital=()=>db().schema('hospital');
 const core=()=>db().schema('core');
 const esc=v=>api()?.esc?api().esc(v):String(v??'');
 const notify=(m,k)=>api()?.toast?.(m,k);
 const statusLabels={
  submitted:'Submetido',triage:'Em triagem',approved:'Aprovado',rejected:'Rejeitado',converted:'Convertido em ordem',cancelled:'Cancelado',
  assigned:'Atribuída',in_progress:'Em execução',waiting_parts:'A aguardar peças',completed:'Concluída',validated:'Validada',
  new:'Novo',waiting_user:'A aguardar utilizador',waiting_vendor:'A aguardar fornecedor',resolved:'Resolvido',closed:'Fechado',reopened:'Reaberto'
 };
 const priorityLabels={low:'Baixa',normal:'Normal',high:'Alta',critical:'Crítica'};
 const dateLabel=v=>v?new Date(v).toLocaleString('pt-PT',{dateStyle:'short',timeStyle:'short'}):'—';
 const badge=(v)=>'<span class="status">'+esc(statusLabels[v]||priorityLabels[v]||v||'—')+'</span>';
 const empty=(s)=>'<div class="empty">'+esc(s)+'</div>';
 function render(code){
  state.code=code;state.selectedTicket=null;
  const head=api().pageHead(code==='maintenance'?'Manutenção e infra-estruturas':'Informática e Helpdesk',
    code==='maintenance'?'Pedidos de intervenção, ordens de serviço e histórico técnico.':'Assistência aos colaboradores, tickets, atribuições e níveis de serviço.');
  const html=code==='maintenance'?renderMaintenance():renderHelpdesk();
  queueMicrotask(()=>refresh().catch(e=>notify(e.message||'Não foi possível carregar a área.','error')));
  return head+html;
 }
 function scopeForm(prefix){
  return '<div class="form-grid">'+
   '<div class="field"><label>Unidade *</label><select id="'+prefix+'Facility" name="facility_id" required><option value="">A carregar unidades…</option></select></div>'+
   '<div class="field"><label>Departamento *</label><select id="'+prefix+'Department" name="department_id" required><option value="">Seleccione a unidade primeiro</option></select></div></div>';
 }
 function renderMaintenance(){
  return '<section class="panel"><div class="panel-head"><div><h2>Novo pedido de manutenção</h2><p class="small muted">Comunique avarias, inspecções e necessidades de manutenção da sua unidade.</p></div><button class="btn btn-outline" type="button" data-mh-action="refresh">Actualizar</button></div>'+
   '<form id="mhMaintenanceRequestForm">'+scopeForm('mhM')+
   '<div class="form-grid"><div class="field"><label>Tipo de pedido</label><select name="request_type"><option value="breakdown">Avaria</option><option value="preventive">Manutenção preventiva</option><option value="inspection">Inspecção</option><option value="safety">Segurança</option><option value="other">Outro</option></select></div>'+
   '<div class="field"><label>Prioridade</label><select name="priority"><option value="normal">Normal</option><option value="low">Baixa</option><option value="high">Alta</option><option value="critical">Crítica</option></select></div>'+
   '<div class="field wide"><label>Assunto *</label><input name="title" required maxlength="180" placeholder="Ex.: Avaria no sistema de climatização"></div>'+
   '<div class="field wide"><label>Descrição *</label><textarea name="description" required maxlength="5000" rows="3" placeholder="Descreva o problema, localização e impacto no serviço."></textarea></div></div>'+
   '<div class="toolbar"><button class="btn btn-primary" type="submit">Submeter pedido</button></div></form></section>'+
   '<section class="panel"><div class="panel-head"><div><h2>Pedidos de manutenção</h2><p class="small muted">Pedidos visíveis conforme as permissões da instituição e do departamento.</p></div><span id="mhMaintenanceCount" class="status">—</span></div><div id="mhMaintenanceRequests">'+empty('A carregar pedidos…')+'</div></section>'+
   '<section class="panel"><div class="panel-head"><div><h2>Ordens de serviço</h2><p class="small muted">Atribuição, execução, intervenção e validação da reposição do serviço.</p></div></div><div id="mhMaintenanceOrders">'+empty('A carregar ordens…')+'</div></section>'+
   '<section class="panel"><h2>Registar intervenção técnica</h2><form id="mhInterventionForm"><div class="form-grid"><div class="field wide"><label>Ordem de serviço *</label><select name="work_order_id" id="mhInterventionOrder" required><option value="">Seleccione uma ordem</option></select></div><div class="field wide"><label>Trabalho efectuado *</label><textarea name="work_summary" required maxlength="5000" rows="3"></textarea></div><div class="field"><label>Tempo (minutos)</label><input name="minutes_spent" type="number" min="0" step="1"></div><div class="field"><label>Resultado</label><select name="outcome"><option value="in_progress">Em curso</option><option value="resolved">Resolvido</option><option value="needs_parts">Aguarda peças</option><option value="escalated">Escalado</option></select></div><div class="field wide"><label>Materiais utilizados (descrição)</label><textarea name="materials_notes" maxlength="2000" rows="2" placeholder="Sem criar stock paralelo; materiais serão ligados ao aprovisionamento numa fase seguinte."></textarea></div></div><button class="btn btn-primary" type="submit">Guardar intervenção</button></form></section>'+
   '<div id="mhMaintenanceNotice" class="notice warn hidden"></div>';
 }
 function renderHelpdesk(){
  return '<section class="panel"><div class="panel-head"><div><h2>Abrir pedido de assistência</h2><p class="small muted">Registe dificuldades com computadores, aplicações, ERP, rede, impressão ou acessos.</p></div><button class="btn btn-outline" type="button" data-mh-action="refresh">Actualizar</button></div>'+
   '<form id="mhTicketForm">'+scopeForm('mhT')+
   '<div class="form-grid"><div class="field"><label>Categoria</label><select name="category"><option value="hardware">Equipamento informático</option><option value="software">Software</option><option value="erp">NOVA HOSPITAL ERP</option><option value="network">Rede / Internet / Wi-Fi</option><option value="printing">Impressoras</option><option value="account_access">Contas e acessos</option><option value="security_incident">Incidente de segurança</option><option value="other">Outro</option></select></div>'+
   '<div class="field"><label>Impacto</label><select name="impact"><option value="medium">Médio</option><option value="low">Baixo</option><option value="high">Alto</option></select></div>'+
   '<div class="field"><label>Urgência</label><select name="urgency"><option value="medium">Média</option><option value="low">Baixa</option><option value="high">Alta</option></select></div>'+
   '<div class="field"><label>Prioridade</label><select name="priority"><option value="normal">Normal</option><option value="low">Baixa</option><option value="high">Alta</option><option value="critical">Crítica</option></select></div>'+
   '<div class="field wide"><label>Assunto *</label><input name="subject" required maxlength="180" placeholder="Ex.: Não consigo aceder ao módulo de pacientes"></div>'+
   '<div class="field wide"><label>Descrição *</label><textarea name="description" required maxlength="5000" rows="3" placeholder="Indique o que aconteceu, desde quando e o equipamento/área afectada. Não inclua palavras-passe, tokens ou códigos de recuperação."></textarea></div></div>'+
   '<button class="btn btn-primary" type="submit">Enviar pedido ao Helpdesk</button></form></section>'+
   '<section class="panel"><div class="panel-head"><div><h2>Tickets de suporte</h2><p class="small muted">A lista respeita o acesso aos próprios pedidos e às filas de suporte autorizadas.</p></div><span id="mhTicketCount" class="status">—</span></div><div id="mhTickets">'+empty('A carregar tickets…')+'</div></section>'+
   '<section class="panel"><div class="panel-head"><div><h2>Detalhe e comunicação</h2><p class="small muted">Seleccione um ticket para consultar o histórico e responder.</p></div></div><div id="mhTicketDetail">'+empty('Nenhum ticket seleccionado.')+'</div></section>'+
   '<section class="panel"><h2>Configuração de SLA</h2><p class="small muted">Os prazos são calculados em minutos corridos nesta primeira versão. Calendários de serviço, feriados e pausas serão integrados numa fase própria.</p><form id="mhSlaForm"><div class="form-grid"><div class="field"><label>Prioridade</label><select name="priority"><option value="low">Baixa</option><option value="normal">Normal</option><option value="high">Alta</option><option value="critical">Crítica</option></select></div><div class="field"><label>Primeira resposta (minutos)</label><input name="response_minutes" type="number" min="1" required></div><div class="field"><label>Resolução (minutos)</label><input name="resolution_minutes" type="number" min="1" required></div></div><button class="btn btn-outline" type="submit">Guardar SLA</button></form><div id="mhSlaList">'+empty('A carregar políticas de SLA…')+'</div></section>'+
   '<div class="notice warn">Não introduza palavras-passe, tokens, chaves privadas, códigos de recuperação ou dados clínicos de pacientes nos tickets. Os anexos serão activados depois de implementadas políticas de Storage específicas para Helpdesk.</div>';
 }
 async function loadScope(){
  const [f,d]=await Promise.all([
   core().from('facilities').select('id,name,facility_code').eq('organization_id',org()).order('name'),
   core().from('departments').select('id,name,facility_id,department_code').eq('organization_id',org()).order('name')
  ]);
  if(f.error)throw f.error;if(d.error)throw d.error;
  state.facilities=f.data||[];state.departments=d.data||[];
  ['mhMFacility','mhTFacility'].forEach(id=>fillSelect(id,state.facilities,'Seleccione a unidade'));
  updateDepartments('mhM');updateDepartments('mhT');
  if(!state.departments.length){
   const n=document.getElementById('mhMaintenanceNotice');
   if(n){n.classList.remove('hidden');n.textContent='Ainda não existem departamentos registados nesta instituição. O administrador deve configurar as unidades e departamentos e atribuir o âmbito aos utilizadores antes de abrir pedidos.';}
  }
 }
 function fillSelect(id,rows,placeholder){
  const el=document.getElementById(id);if(!el)return;
  el.innerHTML='<option value="">'+esc(placeholder)+'</option>'+rows.map(x=>'<option value="'+esc(x.id)+'">'+esc(x.name||x.facility_code||x.id)+'</option>').join('');
 }
 function updateDepartments(prefix){
  const f=document.getElementById(prefix+'Facility'),d=document.getElementById(prefix+'Department');if(!f||!d)return;
  const rows=state.departments.filter(x=>x.facility_id===f.value);
  fillSelect(prefix+'Department',rows,'Seleccione o departamento');
 }
 async function refresh(){
  if(!api()?.supabase||!org())return;
  state.loading=true;
  try{
   await loadScope();
   if(state.code==='maintenance')await loadMaintenance();
   if(state.code==='it_support')await loadHelpdesk();
  }finally{state.loading=false;}
 }
 async function loadMaintenance(){
  const [rq,wo]=await Promise.all([
   hospital().from('maintenance_requests').select('id,request_code,title,status,priority,request_type,requested_at,facility_id,department_id,requester_user_id').eq('organization_id',org()).order('requested_at',{ascending:false}).limit(100),
   hospital().from('maintenance_work_orders').select('id,order_code,request_id,status,priority,assigned_to,facility_id,due_at,created_at,resolution_summary').eq('organization_id',org()).order('created_at',{ascending:false}).limit(100)
  ]);
  if(rq.error)throw rq.error;if(wo.error)throw wo.error;
  state.requests=rq.data||[];state.orders=wo.data||[];
  const count=document.getElementById('mhMaintenanceCount');if(count)count.textContent=state.requests.length+' pedidos';
  const list=document.getElementById('mhMaintenanceRequests');
  if(list)list.innerHTML=state.requests.length?'<div class="table-wrap"><table><thead><tr><th>Referência</th><th>Pedido</th><th>Prioridade</th><th>Estado</th><th>Data</th><th></th></tr></thead><tbody>'+state.requests.map(x=>'<tr><td>'+esc(x.request_code)+'</td><td>'+esc(x.title)+'</td><td>'+badge(x.priority)+'</td><td>'+badge(x.status)+'</td><td>'+dateLabel(x.requested_at)+'</td><td>'+(x.status==='submitted'||x.status==='triage'?'<button class="btn btn-outline small" data-mh-action="create-order" data-id="'+esc(x.id)+'">Criar ordem</button>':'')+'</td></tr>').join('')+'</tbody></table></div>':empty('Ainda não existem pedidos de manutenção visíveis.');
  const orders=document.getElementById('mhMaintenanceOrders');
  if(orders)orders.innerHTML=state.orders.length?'<div class="table-wrap"><table><thead><tr><th>Ordem</th><th>Estado</th><th>Prioridade</th><th>Prazo</th><th>Responsável</th><th>Acções</th></tr></thead><tbody>'+state.orders.map(x=>'<tr><td>'+esc(x.order_code)+'</td><td>'+badge(x.status)+'</td><td>'+badge(x.priority)+'</td><td>'+dateLabel(x.due_at)+'</td><td>'+(x.assigned_to===user()?.id?'A mim':x.assigned_to?'Atribuída':'Por atribuir')+'</td><td><div class="toolbar">'+(x.status==='approved'||x.status==='assigned'?'<button class="btn btn-outline small" data-mh-action="assign-order" data-id="'+esc(x.id)+'">Atribuir a mim</button>':'')+(x.status==='assigned'?'<button class="btn btn-outline small" data-mh-action="start-order" data-id="'+esc(x.id)+'">Iniciar</button>':'')+(x.status==='in_progress'||x.status==='waiting_parts'?'<button class="btn btn-outline small" data-mh-action="complete-order" data-id="'+esc(x.id)+'">Concluir</button>':'')+(x.status==='completed'?'<button class="btn btn-primary small" data-mh-action="validate-order" data-id="'+esc(x.id)+'">Validar</button>':'')+'</div></td></tr>').join('')+'</tbody></table></div>':empty('Ainda não existem ordens de serviço.');
  const select=document.getElementById('mhInterventionOrder');if(select)select.innerHTML='<option value="">Seleccione uma ordem</option>'+state.orders.filter(x=>['assigned','in_progress','waiting_parts'].includes(x.status)).map(x=>'<option value="'+esc(x.id)+'">'+esc(x.order_code)+' · '+esc(statusLabels[x.status]||x.status)+'</option>').join('');
 }
 async function loadHelpdesk(){
  const [t,s]=await Promise.all([
   hospital().from('it_support_tickets').select('id,ticket_code,subject,category,status,priority,created_at,requester_user_id,assigned_to,facility_id,response_due_at,resolution_due_at').eq('organization_id',org()).order('created_at',{ascending:false}).limit(100),
   hospital().from('it_support_sla_policies').select('id,priority,response_minutes,resolution_minutes,active').eq('organization_id',org()).order('priority')
  ]);
  if(t.error)throw t.error;if(s.error)throw s.error;
  state.tickets=t.data||[];state.sla=s.data||[];
  const count=document.getElementById('mhTicketCount');if(count)count.textContent=state.tickets.length+' tickets';
  const list=document.getElementById('mhTickets');
  if(list)list.innerHTML=state.tickets.length?'<div class="table-wrap"><table><thead><tr><th>Referência</th><th>Assunto</th><th>Prioridade</th><th>Estado</th><th>Data</th><th></th></tr></thead><tbody>'+state.tickets.map(x=>'<tr><td>'+esc(x.ticket_code)+'</td><td>'+esc(x.subject)+'</td><td>'+badge(x.priority)+'</td><td>'+badge(x.status)+'</td><td>'+dateLabel(x.created_at)+'</td><td><button class="btn btn-outline small" data-mh-action="open-ticket" data-id="'+esc(x.id)+'">Abrir</button></td></tr>').join('')+'</tbody></table></div>':empty('Ainda não existem tickets visíveis.');
  const sla=document.getElementById('mhSlaList');
  if(sla)sla.innerHTML=state.sla.length?'<div class="table-wrap"><table><thead><tr><th>Prioridade</th><th>Resposta</th><th>Resolução</th><th>Estado</th></tr></thead><tbody>'+state.sla.map(x=>'<tr><td>'+esc(priorityLabels[x.priority])+'</td><td>'+esc(x.response_minutes)+' min</td><td>'+esc(x.resolution_minutes)+' min</td><td>'+badge(x.active?'active':'inactive')+'</td></tr>').join('')+'</tbody></table></div>':empty('Ainda não existem políticas de SLA configuradas.');
  if(state.selectedTicket&&state.tickets.some(x=>x.id===state.selectedTicket))await loadTicketDetail();
 }
 async function loadTicketDetail(){
  const host=document.getElementById('mhTicketDetail');if(!host)return;
  const t=state.tickets.find(x=>x.id===state.selectedTicket);if(!t){host.innerHTML=empty('Ticket não encontrado ou sem acesso.');return;}
  const {data,error}=await hospital().from('it_support_messages').select('id,author_user_id,visibility,message,created_at').eq('organization_id',org()).eq('ticket_id',t.id).order('created_at');
  if(error)throw error;state.messages=data||[];
  host.innerHTML='<div class="panel-head"><div><h3>'+esc(t.ticket_code)+' · '+esc(t.subject)+'</h3><p class="small muted">'+esc(t.category)+' · '+esc(statusLabels[t.status]||t.status)+' · '+esc(priorityLabels[t.priority]||t.priority)+'</p></div></div>'+
   (state.messages.length?'<div class="stack">'+state.messages.map(m=>'<div class="notice"><div class="small muted">'+(m.author_user_id===user()?.id?'Eu':'Colaborador / Suporte')+' · '+dateLabel(m.created_at)+'</div><p>'+esc(m.message)+'</p></div>').join('')+'</div>':empty('Ainda não existem mensagens neste ticket.'))+
   '<form id="mhTicketMessageForm" data-ticket-id="'+esc(t.id)+'"><div class="field"><label>Mensagem</label><textarea name="message" required maxlength="8000" rows="3" placeholder="Escreva uma resposta para o pedido."></textarea></div><button class="btn btn-primary" type="submit">Enviar resposta</button></form>'+
   '<div class="toolbar">'+(t.status!=='resolved'&&t.status!=='closed'?'<button class="btn btn-outline small" data-mh-action="take-ticket" data-id="'+esc(t.id)+'">Atribuir a mim</button><button class="btn btn-outline small" data-mh-action="resolve-ticket" data-id="'+esc(t.id)+'">Marcar resolvido</button>':'')+(t.status==='resolved'?'<button class="btn btn-outline small" data-mh-action="close-ticket" data-id="'+esc(t.id)+'">Fechar ticket</button>':'')+(t.status==='closed'?'<button class="btn btn-outline small" data-mh-action="reopen-ticket" data-id="'+esc(t.id)+'">Reabrir</button>':'')+'</div>';
 }
 async function createMaintenanceRequest(form){
  const fd=new FormData(form),payload={organization_id:org(),facility_id:fd.get('facility_id'),department_id:fd.get('department_id'),requester_user_id:user()?.id,request_type:fd.get('request_type'),priority:fd.get('priority'),title:String(fd.get('title')||'').trim(),description:String(fd.get('description')||'').trim()};
  const {error}=await hospital().from('maintenance_requests').insert(payload);if(error)throw error;
  form.reset();notify('Pedido de manutenção submetido.');await refresh();
 }
 async function createTicket(form){
  const fd=new FormData(form),payload={organization_id:org(),facility_id:fd.get('facility_id'),department_id:fd.get('department_id'),requester_user_id:user()?.id,category:fd.get('category'),impact:fd.get('impact'),urgency:fd.get('urgency'),priority:fd.get('priority'),subject:String(fd.get('subject')||'').trim(),description:String(fd.get('description')||'').trim()};
  const {data,error}=await hospital().from('it_support_tickets').insert(payload).select('id').single();if(error)throw error;
  form.reset();state.selectedTicket=data?.id||null;notify('Ticket enviado ao Helpdesk.');await refresh();
 }
 async function createOrder(id){
  const r=state.requests.find(x=>x.id===id);if(!r)throw new Error('Pedido não encontrado.');
  const {error}=await hospital().from('maintenance_work_orders').insert({organization_id:org(),facility_id:r.facility_id,department_id:r.department_id,request_id:r.id,priority:r.priority,created_by:user()?.id});
  if(error)throw error;
  const upd=await hospital().from('maintenance_requests').update({status:'converted'}).eq('id',r.id).eq('organization_id',org());
  notify(upd.error?'Ordem criada; o estado do pedido requer validação do responsável.':'Ordem de serviço criada.');await refresh();
 }
 async function updateOrder(id,values){
  const {error}=await hospital().from('maintenance_work_orders').update(values).eq('id',id).eq('organization_id',org());if(error)throw error;
  notify('Ordem de serviço actualizada.');await refresh();
 }
 async function saveIntervention(form){
  const fd=new FormData(form),payload={organization_id:org(),facility_id:state.orders.find(x=>x.id===fd.get('work_order_id'))?.facility_id,work_order_id:fd.get('work_order_id'),performed_by:user()?.id,work_summary:String(fd.get('work_summary')||'').trim(),minutes_spent:fd.get('minutes_spent')?Number(fd.get('minutes_spent')):null,materials_notes:String(fd.get('materials_notes')||'').trim()||null,outcome:fd.get('outcome')};
  if(!payload.facility_id)throw new Error('Seleccione uma ordem de serviço válida.');
  const {error}=await hospital().from('maintenance_interventions').insert(payload);if(error)throw error;
  form.reset();notify('Intervenção registada no histórico.');await refresh();
 }
 async function sendMessage(form){
  const fd=new FormData(form),ticketId=form.dataset.ticketId;
  const {error}=await hospital().from('it_support_messages').insert({organization_id:org(),facility_id:state.tickets.find(x=>x.id===ticketId)?.facility_id,ticket_id:ticketId,author_user_id:user()?.id,visibility:'requester',message:String(fd.get('message')||'').trim()});
  if(error)throw error;notify('Resposta enviada.');await loadTicketDetail();
 }
 async function saveSla(form){
  const fd=new FormData(form),payload={organization_id:org(),priority:fd.get('priority'),response_minutes:Number(fd.get('response_minutes')),resolution_minutes:Number(fd.get('resolution_minutes')),active:true,created_by:user()?.id};
  const {error}=await hospital().from('it_support_sla_policies').upsert(payload,{onConflict:'organization_id,priority'});if(error)throw error;
  form.reset();notify('Política de SLA guardada.');await refresh();
 }
 document.addEventListener('change',e=>{
  if(e.target?.id==='mhMFacility')updateDepartments('mhM');
  if(e.target?.id==='mhTFacility')updateDepartments('mhT');
 });
 document.addEventListener('submit',e=>{
  const f=e.target;if(!f?.id?.startsWith('mh'))return;
  const handlers={mhMaintenanceRequestForm:createMaintenanceRequest,mhTicketForm:createTicket,mhInterventionForm:saveIntervention,mhTicketMessageForm:sendMessage,mhSlaForm:saveSla};
  const h=handlers[f.id];if(!h)return;e.preventDefault();h(f).catch(err=>notify(err.message||'Não foi possível guardar.','error'));
 });
 document.addEventListener('click',e=>{
  const b=e.target.closest('[data-mh-action]');if(!b)return;
  const id=b.dataset.id,action=b.dataset.mhAction;
  const run=async()=>{
   if(action==='refresh')return refresh();
   if(action==='create-order')return createOrder(id);
   if(action==='assign-order')return updateOrder(id,{assigned_to:user()?.id,status:'assigned'});
   if(action==='start-order')return updateOrder(id,{status:'in_progress',started_at:new Date().toISOString()});
   if(action==='complete-order'){const summary=window.prompt('Descreva a resolução técnica:');if(!summary)return;return updateOrder(id,{status:'completed',completed_at:new Date().toISOString(),resolution_summary:summary});}
   if(action==='validate-order')return updateOrder(id,{status:'validated',validated_by:user()?.id,validated_at:new Date().toISOString()});
   if(action==='open-ticket'){state.selectedTicket=id;return loadTicketDetail();}
   if(action==='take-ticket')return updateTicket(id,{assigned_to:user()?.id,assigned_at:new Date().toISOString(),status:'assigned'});
   if(action==='resolve-ticket')return updateTicket(id,{status:'resolved',resolved_at:new Date().toISOString()});
   if(action==='close-ticket')return updateTicket(id,{status:'closed',closed_at:new Date().toISOString()});
   if(action==='reopen-ticket')return updateTicket(id,{status:'reopened',closed_at:null,resolved_at:null});
  };
  run().catch(err=>notify(err.message||'Operação não autorizada ou indisponível.','error'));
 });
 async function updateTicket(id,values){
  const {error}=await hospital().from('it_support_tickets').update(values).eq('id',id).eq('organization_id',org());if(error)throw error;
  notify('Ticket actualizado.');await refresh();
 }
 window.NOVA_MaintenanceHelpdeskModule={render,refresh};
})();
