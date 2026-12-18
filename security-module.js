/* OT-008 — Centro de Segurança e Auditoria
 * Consulta apenas. A política RLS audit_events_read_auditor exige audit.read.
 * Não apresenta metadata bruta nem permite alterar/apagar eventos.
 */
(function(){
  'use strict';
  const api=()=>window.NOVA_ERP_API;
  const state={events:[],total:0,loading:false,range:'30',search:'',error:null};
  const esc=s=>api().esc(String(s==null?'':s));
  const dateLabel=v=>{if(!v)return '—';const d=new Date(v);return Number.isNaN(d.getTime())?'—':d.toLocaleString('pt-PT',{dateStyle:'short',timeStyle:'short'});};
  const rangeStart=()=>{const d=new Date();d.setDate(d.getDate()-Number(state.range));return d.toISOString();};
  function render(){
    return api().pageHead('Segurança e auditoria','Consulta rastreável de operações da instituição activa.')+
      '<div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(180px,1fr))">'+
      '<div class="stat"><div class="label">Eventos no período</div><div class="value" id="secTotal">—</div><div class="hint">Sujeito à permissão audit.read</div></div>'+
      '<div class="stat"><div class="label">Registos apresentados</div><div class="value" id="secShown">—</div><div class="hint">Até 100 eventos recentes</div></div>'+
      '<div class="stat"><div class="label">Integridade do histórico</div><div class="value" style="font-size:17px">Append-only</div><div class="hint">Alteração e eliminação bloqueadas</div></div>'+
      '</div>'+
      '<section class="panel"><div class="panel-head"><div><h2>Histórico de auditoria</h2><p class="small muted">Eventos da instituição seleccionada. Os registos são apenas de leitura.</p></div><button class="btn btn-outline" id="secRefresh" type="button">Actualizar</button></div>'+
      '<div class="toolbar"><select id="secRange" aria-label="Período"><option value="7">Últimos 7 dias</option><option value="30" selected>Últimos 30 dias</option><option value="90">Últimos 90 dias</option></select><input id="secSearch" type="search" placeholder="Pesquisar acção, módulo ou utilizador" aria-label="Pesquisar auditoria"></div>'+
      '<div id="secNotice" class="notice" style="margin-top:14px">A carregar eventos autorizados…</div>'+
      '<div class="table-wrap"><table><thead><tr><th>Data e hora</th><th>Tipo</th><th>Acção</th><th>Recurso</th><th>Responsável</th><th>Unidade</th></tr></thead><tbody id="secRows"><tr><td colspan="6" class="empty">A carregar…</td></tr></tbody></table></div></section>'+
      '<section class="panel"><div class="panel-head"><div><h2>Sessão e autenticação</h2><p class="small muted">Estado da sessão actualmente autenticada e factores de autenticação disponíveis.</p></div><button class="btn btn-outline" id="secPostureRefresh" type="button">Actualizar estado</button></div><div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(180px,1fr))"><div class="stat"><div class="label">Nível de autenticação</div><div class="value" id="secAal" style="font-size:18px">A verificar…</div><div class="hint">Nível reportado pelo Supabase Auth</div></div><div class="stat"><div class="label">MFA registada</div><div class="value" id="secMfa" style="font-size:18px">A verificar…</div><div class="hint">Factores associados à conta</div></div><div class="stat"><div class="label">Expiração da sessão</div><div class="value" id="secSessionExpiry" style="font-size:15px">A verificar…</div><div class="hint">Sessão deste dispositivo</div></div></div><div class="toolbar" style="margin-top:14px"><button class="btn btn-outline" id="secLocalSignOut" type="button">Terminar sessão neste dispositivo</button><span class="small muted" id="secPostureNotice">Não altera sessões de outros dispositivos.</span></div></section>'+
      '<section class="panel"><h2>Controlos de segurança activos</h2><div class="two-col">'+
      '<div><span class="status">Activo</span><p class="small">Histórico de auditoria protegido contra UPDATE e DELETE.</p></div>'+
      '<div><span class="status">Activo</span><p class="small">Leitura condicionada à permissão institucional audit.read e às políticas RLS.</p></div>'+
      '<div><span class="status">Activo</span><p class="small">Eventos associados à organização e, quando aplicável, à unidade.</p></div>'+
      '<div><span class="status warn">Pendente</span><p class="small">Revisão de sessões, autenticação reforçada e testes de isolamento multi-instituição.</p></div>'+
      '</div></section>';
  }
  function visibleRows(){
    const q=state.search.trim().toLowerCase();
    return state.events.filter(e=>!q||[e.event_type,e.action,e.resource_type,e.actor_user_id,e.facility_id].some(v=>String(v||'').toLowerCase().includes(q)));
  }
  function paint(){
    const $=api().$;
    const rows=visibleRows();
    if($('secTotal'))$('secTotal').textContent=String(state.total);
    if($('secShown'))$('secShown').textContent=String(rows.length);
    const body=$('secRows');if(!body)return;
    if(!rows.length){body.innerHTML='<tr><td colspan="6" class="empty">Não existem eventos para os filtros seleccionados.</td></tr>';return;}
    body.innerHTML=rows.map(e=>'<tr><td>'+esc(dateLabel(e.occurred_at))+'</td><td>'+esc(e.event_type)+'</td><td><b>'+esc(e.action)+'</b></td><td>'+esc(e.resource_type)+(e.resource_id?'<div class="small muted">'+esc(e.resource_id)+'</div>':'')+'</td><td>'+esc(e.actor_user_id||'Sistema')+'</td><td>'+esc(e.facility_id||'—')+'</td></tr>').join('');
  }
  async function load(){
    const $=api().$;if(state.loading)return;state.loading=true;state.error=null;loadSessionPosture();
    if($('secNotice')){$('secNotice').className='notice';$('secNotice').textContent='A consultar o histórico autorizado…';}
    if($('secRows'))$('secRows').innerHTML='<tr><td colspan="6" class="empty">A carregar…</td></tr>';
    try{
      const db=api().supabase, organizationId=api().org();
      if(!db||!organizationId)throw new Error('A sessão ou a instituição activa não está disponível.');
      const schema=db.schema('audit');
      const countRes=await schema.from('audit_events').select('id',{count:'exact',head:true}).eq('organization_id',organizationId).gte('occurred_at',rangeStart());
      if(countRes.error)throw countRes.error;
      const dataRes=await schema.from('audit_events').select('id,organization_id,facility_id,actor_user_id,event_type,action,resource_type,resource_id,occurred_at').eq('organization_id',organizationId).gte('occurred_at',rangeStart()).order('occurred_at',{ascending:false}).limit(100);
      if(dataRes.error)throw dataRes.error;
      state.total=countRes.count||0;state.events=dataRes.data||[];
      if($('secNotice')){$('secNotice').className='notice';$('secNotice').textContent='Consulta concluída. A visualização respeita a permissão audit.read e as políticas RLS.';}
      paint();
    }catch(err){
      state.events=[];state.total=0;
      const message=String(err&&err.message||'Falha ao consultar auditoria');
      if($('secNotice')){$('secNotice').className='notice warn';$('secNotice').textContent=/permission|policy|row-level|rls|denied|not allowed/i.test(message)?'A sua conta não tem permissão para consultar a auditoria desta instituição. Solicite ao administrador a atribuição de audit.read.':'Não foi possível consultar a auditoria: '+message;}
      if($('secRows'))$('secRows').innerHTML='<tr><td colspan="6" class="empty">Consulta indisponível.</td></tr>';
    }finally{state.loading=false;}
  }
  async function loadSessionPosture(){
    const $=api().$;const auth=api().supabase&&api().supabase.auth;
    if(!auth)return;
    try{
      const [sessionResult,aalResult,factorResult]=await Promise.all([
        auth.getSession(),
        auth.mfa.getAuthenticatorAssuranceLevel().catch(()=>({data:null})),
        auth.mfa.listFactors().catch(()=>({data:null}))
      ]);
      const session=sessionResult.data&&sessionResult.data.session;
      const aal=aalResult.data&&aalResult.data.currentLevel||'Indisponível';
      const factors=factorResult.data?([...((factorResult.data.totp)||[]),...((factorResult.data.phone)||[])].filter(x=>x.status==='verified')):[];
      if($('secAal'))$('secAal').textContent=aal;
      if($('secMfa'))$('secMfa').textContent=factors.length?'Configurada ('+factors.length+')':'Não configurada';
      if($('secSessionExpiry'))$('secSessionExpiry').textContent=session&&session.expires_at?dateLabel(session.expires_at*1000):'Indisponível';
      if($('secPostureNotice'))$('secPostureNotice').textContent=factors.length?'A conta tem factores MFA verificados. A exigência de MFA depende da política institucional.':'Não foi detectado factor MFA verificado nesta conta.';
    }catch(err){
      if($('secAal'))$('secAal').textContent='Indisponível';
      if($('secMfa'))$('secMfa').textContent='Indisponível';
      if($('secSessionExpiry'))$('secSessionExpiry').textContent='Indisponível';
      if($('secPostureNotice'))$('secPostureNotice').textContent='Não foi possível consultar o estado da sessão.';
    }
  }
  function bind(){
    const $=api().$;
    if($('secRefresh'))$('secRefresh').addEventListener('click',()=>load());
    if($('secPostureRefresh'))$('secPostureRefresh').addEventListener('click',()=>loadSessionPosture());
    if($('secLocalSignOut'))$('secLocalSignOut').addEventListener('click',async()=>{try{const {error}=await api().supabase.auth.signOut({scope:'local'});if(error)throw error;window.location.reload();}catch(err){api().toast(err.message||'Não foi possível terminar a sessão.','error');}});
    if($('secRange'))$('secRange').addEventListener('change',e=>{state.range=e.target.value;load();});
    if($('secSearch'))$('secSearch').addEventListener('input',e=>{state.search=e.target.value;paint();});
  }
  window.NOVA_SecurityModule={render:render,bind:bind,load:load,loadSessionPosture:loadSessionPosture};
})();