/* OT-023 — Comunicação Institucional
 * Mensagens internas individuais e comunicados institucionais.
 * Sem anexos nem dados clínicos; isolamento por organização via RLS.
 */
(function(){
 'use strict';
 const api=()=>window.NOVA_ERP_API;
 const state={messages:[],announcements:[],recipients:[],profiles:{},readAnnouncementIds:new Set(),canRead:false,canSend:false,canAnnounce:false,loading:false};
 const esc=s=>api().esc(String(s==null?'':s));
 const dateLabel=v=>{if(!v)return '—';const d=new Date(v);return Number.isNaN(d.getTime())?'—':d.toLocaleString('pt-PT',{dateStyle:'short',timeStyle:'short'});};
 const userId=()=>api().currentUser&&api().currentUser.id;
 const db=()=>api().supabase;
 const org=()=>api().org();
 const profileName=id=>state.profiles[id]||('Utilizador '+String(id||'').slice(0,8));
 function render(){
  return api().pageHead('Comunicação institucional','Mensagens internas e comunicados da instituição activa.')+
   '<div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(170px,1fr))">'+
   '<div class="stat"><div class="label">Mensagens recebidas</div><div class="value" id="comUnreadMessages">—</div><div class="hint">Por ler</div></div>'+
   '<div class="stat"><div class="label">Comunicados activos</div><div class="value" id="comAnnouncementCount">—</div><div class="hint">Publicados na instituição</div></div>'+
   '<div class="stat"><div class="label">Destinatários disponíveis</div><div class="value" id="comRecipientsCount">—</div><div class="hint">Membros activos</div></div></div>'+
   '<div class="panel"><div class="panel-head"><div><h2>Mensagens internas</h2><p class="small muted">Comunicação individual entre profissionais da mesma instituição.</p></div><button class="btn btn-outline" id="comRefresh" type="button">Actualizar</button></div>'+
   '<form id="comMessageForm"><div class="form-grid">'+
   '<div class="field"><label for="comRecipient">Destinatário *</label><select id="comRecipient" required><option value="">A carregar destinatários…</option></select></div>'+
   '<div class="field"><label for="comSubject">Assunto *</label><input id="comSubject" maxlength="160" required placeholder="Assunto da mensagem"></div>'+
   '<div class="field wide"><label for="comBody">Mensagem *</label><textarea id="comBody" rows="4" maxlength="8000" required placeholder="Escreva a mensagem institucional. Não inclua dados clínicos de pacientes."></textarea></div></div>'+
   '<div class="toolbar"><button class="btn btn-primary" id="comSend" type="submit">Enviar mensagem</button><span class="small muted" id="comMessageFeedback">Acesso condicionado à permissão communications.send.</span></div></form>'+
   '<div id="comMessageNotice" class="notice">A carregar mensagens…</div><div id="comMessagesList"></div></div>'+
   '<div class="panel"><div class="panel-head"><div><h2>Comunicados institucionais</h2><p class="small muted">Avisos gerais, orientações e informação operacional.</p></div></div>'+
   '<div id="comAnnouncementComposer" class="hidden"><form id="comAnnouncementForm"><div class="form-grid"><div class="field"><label for="comAnnouncementTitle">Título *</label><input id="comAnnouncementTitle" maxlength="180" required></div><div class="field"><label for="comAnnouncementPriority">Prioridade</label><select id="comAnnouncementPriority"><option value="normal">Normal</option><option value="important">Importante</option><option value="urgent">Urgente</option></select></div><div class="field wide"><label for="comAnnouncementBody">Comunicado *</label><textarea id="comAnnouncementBody" rows="4" maxlength="12000" required></textarea></div></div><button class="btn btn-primary" type="submit">Publicar comunicado</button></form></div>'+
   '<div id="comAnnouncementNotice" class="notice">A carregar comunicados…</div><div id="comAnnouncementsList"></div></div>'+
   '<div class="notice warn">Utilize este módulo para comunicação administrativa. Não envie diagnósticos, resultados, prescrições ou outros dados clínicos identificáveis por mensagens gerais.</div>';
 }
 function paint(){
  const $=api().$;
  if($('comUnreadMessages'))$('comUnreadMessages').textContent=String(state.messages.filter(m=>m.recipient_user_id===userId()&&!m.read_at).length);
  if($('comAnnouncementCount'))$('comAnnouncementCount').textContent=String(state.announcements.length);
  if($('comRecipientsCount'))$('comRecipientsCount').textContent=String(state.recipients.length);
  if($('comMessageForm'))$('comMessageForm').classList.toggle('hidden',!state.canRead||!state.canSend);
  if($('comMessageFeedback'))$('comMessageFeedback').textContent=!state.canRead?'A sua conta não tem a permissão communications.read.':(state.canSend?'Envio disponível para membros activos da instituição.':'A sua conta não tem a permissão communications.send.');
  const select=$('comRecipient');
  if(select){select.innerHTML='<option value="">Seleccione o destinatário</option>'+state.recipients.map(u=>'<option value="'+esc(u.user_id)+'">'+esc(u.name)+'</option>').join('');select.disabled=!state.canSend||!state.recipients.length;}
  if($('comSend'))$('comSend').disabled=!state.canSend||!state.recipients.length;
  if($('comAnnouncementComposer'))$('comAnnouncementComposer').classList.toggle('hidden',!state.canAnnounce);
  const msgHost=$('comMessagesList');
  if(msgHost){
   if(!state.messages.length)msgHost.innerHTML='<div class="empty">Ainda não existem mensagens nesta caixa.</div>';
   else msgHost.innerHTML='<div class="table-wrap"><table><thead><tr><th>Data</th><th>Direcção</th><th>Contacto</th><th>Assunto</th><th>Estado</th><th></th></tr></thead><tbody>'+state.messages.map(m=>{
    const incoming=m.recipient_user_id===userId(),other=incoming?m.sender_user_id:m.recipient_user_id;
    return '<tr><td>'+esc(dateLabel(m.created_at))+'</td><td>'+(incoming?'Recebida':'Enviada')+'</td><td>'+esc(profileName(other))+'</td><td><b>'+esc(m.subject)+'</b><div class="small muted" style="white-space:normal;max-width:360px">'+esc(m.body)+'</div></td><td>'+(incoming?(m.read_at?'<span class="status">Lida</span>':'<span class="status warn">Por ler</span>'):'—')+'</td><td>'+(incoming&&!m.read_at?'<button class="btn btn-outline small" type="button" data-com-read-message="'+esc(m.id)+'">Marcar como lida</button>':'')+'</td></tr>';
   }).join('')+'</tbody></table></div>';
  }
  const annHost=$('comAnnouncementsList');
  if(annHost){
   if(!state.announcements.length)annHost.innerHTML='<div class="empty">Não existem comunicados publicados.</div>';
   else annHost.innerHTML=state.announcements.map(a=>{
    const read=state.readAnnouncementIds.has(a.id);
    const badge=a.priority==='urgent'?'Urgente':a.priority==='important'?'Importante':'Normal';
    return '<article class="panel" style="margin:12px 0;padding:16px"><div class="panel-head"><div><span class="status '+(a.priority==='urgent'?'warn':'')+'">'+badge+'</span> <span class="small muted">'+esc(dateLabel(a.published_at||a.created_at))+'</span><h3 style="margin:9px 0 4px">'+esc(a.title)+'</h3></div><span class="small muted">'+(read?'Lido':'Por ler')+'</span></div><p style="white-space:pre-wrap;margin:0 0 12px">'+esc(a.body)+'</p>'+(read?'':'<button class="btn btn-outline small" type="button" data-com-read-announcement="'+esc(a.id)+'">Confirmar leitura</button>')+'</article>';
   }).join('');
  }
 }
 async function hasPermission(code){
  const {data,error}=await db().schema('core').rpc('has_org_permission',{p_organization_id:org(),p_permission_code:code});
  if(error)throw error;return data===true;
 }
 async function load(){
  if(state.loading)return;state.loading=true;
  const $=api().$;
  if($('comMessageNotice'))$('comMessageNotice').textContent='A consultar mensagens autorizadas…';
  try{
   const current=userId();if(!current||!org()||!db())throw new Error('Sessão ou instituição activa indisponível.');
   const comm=db().schema('communications');
   const canRead=await hasPermission('communications.read');
   if(!canRead)throw new Error('A sua conta não tem a permissão communications.read.');
   const [messages,announcements,reads,canSend,canAnnounce,members]=await Promise.all([
    comm.from('messages').select('id,organization_id,sender_user_id,recipient_user_id,subject,body,created_at,read_at').eq('organization_id',org()).or('sender_user_id.eq.'+current+',recipient_user_id.eq.'+current).order('created_at',{ascending:false}).limit(100),
    comm.from('announcements').select('id,organization_id,title,body,priority,status,published_at,expires_at,created_at').eq('organization_id',org()).eq('status','published').order('published_at',{ascending:false}).limit(100),
    comm.from('announcement_reads').select('announcement_id').eq('organization_id',org()).eq('user_id',current),
    hasPermission('communications.send').catch(()=>false),
    hasPermission('communications.announce').catch(()=>false),
    comm.rpc('list_directory',{p_organization_id:org()})
   ]);
   for(const result of [messages,announcements,reads,members])if(result.error)throw result.error;
   state.messages=messages.data||[];state.announcements=announcements.data||[];state.readAnnouncementIds=new Set((reads.data||[]).map(x=>x.announcement_id));state.canRead=true;state.canSend=canSend;state.canAnnounce=canAnnounce;
   state.profiles={};
   (members.data||[]).forEach(x=>state.profiles[x.user_id]=x.display_name||'Utilizador');
   state.recipients=(members.data||[]).map(x=>({user_id:x.user_id,name:x.display_name||('Utilizador '+x.user_id.slice(0,8))}));
   if($('comMessageNotice')){$('comMessageNotice').className='notice';$('comMessageNotice').textContent='Mensagens carregadas. A lista está limitada aos últimos 100 registos da sua conta.';}
   if($('comAnnouncementNotice'))$('comAnnouncementNotice').textContent='Comunicados publicados e autorizados para a instituição activa.';
   paint();
  }catch(err){
   state.messages=[];state.announcements=[];state.recipients=[];state.canRead=false;state.canSend=false;state.canAnnounce=false;
   if($('comMessageNotice')){$('comMessageNotice').className='notice warn';$('comMessageNotice').textContent='Não foi possível carregar a comunicação: '+String(err.message||err);}
   if($('comAnnouncementNotice'))$('comAnnouncementNotice').textContent='Consulta indisponível.';
   paint();
  }finally{state.loading=false;}
 }
 async function sendMessage(e){
  e.preventDefault();const $=api().$;const btn=$('comSend');if(btn)btn.disabled=true;
  try{
   const payload={organization_id:org(),sender_user_id:userId(),recipient_user_id:$('comRecipient').value,subject:$('comSubject').value.trim(),body:$('comBody').value.trim()};
   if(!payload.recipient_user_id||payload.recipient_user_id===userId()||payload.subject.length<2||payload.body.length<1)throw new Error('Seleccione outro membro e preencha o assunto e a mensagem.');
   const {error}=await db().schema('communications').from('messages').insert(payload);if(error)throw error;
   $('comMessageForm').reset();api().toast('Mensagem enviada.');await load();
  }catch(err){api().toast(err.message||'Falha ao enviar mensagem.','error');}
  finally{if(btn)btn.disabled=!state.canSend||!state.recipients.length;}
 }
 async function publishAnnouncement(e){
  e.preventDefault();const $=api().$;
  try{
   const payload={organization_id:org(),created_by:userId(),title:$('comAnnouncementTitle').value.trim(),body:$('comAnnouncementBody').value.trim(),priority:$('comAnnouncementPriority').value,status:'published',published_at:new Date().toISOString()};
   if(payload.title.length<3||!payload.body)throw new Error('Preencha o título e o conteúdo do comunicado.');
   const {error}=await db().schema('communications').from('announcements').insert(payload);if(error)throw error;
   $('comAnnouncementForm').reset();api().toast('Comunicado publicado.');await load();
  }catch(err){api().toast(err.message||'Falha ao publicar comunicado.','error');}
 }
 async function markMessageRead(id){
  const {error}=await db().schema('communications').from('messages').update({read_at:new Date().toISOString()}).eq('id',id).eq('recipient_user_id',userId());
  if(error)throw error;await load();
 }
 async function markAnnouncementRead(id){
  const {error}=await db().schema('communications').from('announcement_reads').insert({organization_id:org(),announcement_id:id,user_id:userId()});
  if(error&&error.code!=='23505')throw error;await load();
 }
 function bind(){
  const $=api().$;
  if($('comRefresh'))$('comRefresh').addEventListener('click',()=>load());
  if($('comMessageForm'))$('comMessageForm').addEventListener('submit',e=>sendMessage(e));
  if($('comAnnouncementForm'))$('comAnnouncementForm').addEventListener('submit',e=>publishAnnouncement(e));
  if($('comMessagesList'))$('comMessagesList').addEventListener('click',e=>{const b=e.target.closest('[data-com-read-message]');if(b)markMessageRead(b.dataset.comReadMessage).catch(err=>api().toast(err.message||'Falha ao actualizar leitura','error'));});
  if($('comAnnouncementsList'))$('comAnnouncementsList').addEventListener('click',e=>{const b=e.target.closest('[data-com-read-announcement]');if(b)markAnnouncementRead(b.dataset.comReadAnnouncement).catch(err=>api().toast(err.message||'Falha ao confirmar leitura','error'));});
 }
 window.NOVA_CommunicationsModule={render,bind,load};
})();
