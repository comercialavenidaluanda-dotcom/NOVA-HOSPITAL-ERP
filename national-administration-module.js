/* OT-040 / OT-034 — Administração Nacional e Segurança Inteligente (piloto explicável)
 * Fonte nacional: RPC core.api_platform_admin_overview, com validação de platform admin no servidor.
 * Sem acesso directo a dados clínicos, sem escrita e sem acções automáticas.
 */
(function(){
 'use strict';
 const A=()=>window.NOVA_ERP_API;
 const state={data:null,loading:false,error:null};
 const esc=v=>A().esc(String(v==null?'':v));
 const fmt=v=>new Intl.NumberFormat('pt-AO',{maximumFractionDigits:0}).format(Number(v)||0);
 const date=v=>{if(!v)return '—';const d=new Date(v);return Number.isNaN(d.getTime())?'—':d.toLocaleString('pt-PT',{dateStyle:'short',timeStyle:'short'});};
 const provinces=['Cabinda','Zaire','Uíge','Bengo','Luanda','Icolo e Bengo','Cuanza-Norte','Cuanza-Sul','Malanje','Lunda-Norte','Lunda-Sul','Moxico','Moxico Leste','Bié','Huambo','Benguela','Namibe','Huíla','Cunene','Cubango','Cuando'];
 function render(){
  return A().pageHead('Administração Nacional de Saúde','Supervisão da rede institucional, capacidade instalada e segurança administrativa — acesso reservado à Administração Nacional autorizada.')+
  '<div class="panel"><div class="panel-head"><div><h2>Centro de comando nacional</h2><p class="small muted">Indicadores institucionais consolidados a partir do registo central autorizado.</p></div><button class="btn btn-outline" id="nationalAdminRefresh" type="button">Actualizar</button></div><div id="nationalAdminNotice" class="notice">A validar o perfil de administração nacional…</div><div id="nationalAdminKpis" class="grid"></div></div>'+
  '<div class="panel"><div class="panel-head"><div><h2>Rede nacional de instituições</h2><p class="small muted">Instituições e unidades registadas no NOVA HOSPITAL ERP.</p></div></div><div id="nationalAdminOrganizations" class="table-wrap"><div class="empty">Aguardando autorização e dados.</div></div></div>'+
  '<div class="panel"><h2>Cobertura territorial de Angola</h2><p class="small muted">Catálogo territorial previsto: 21 províncias. A associação de municípios, comunas e unidades depende da importação e validação dos registos oficiais; não são estimadas localizações.</p><div class="grid" id="nationalAdminProvinces">'+provinces.map(p=>'<div class="stat"><div class="label">'+esc(p)+'</div><div class="value" style="font-size:15px">Por validar</div><div class="hint">Associação territorial pendente</div></div>').join('')+'</div><div class="notice warn">Não existe ainda uma associação territorial normalizada confirmada para as unidades registadas. Este painel não atribui hospitais a províncias por inferência.</div></div>'+
  '<div class="panel"><div class="panel-head"><div><h2>NOVA AI — Segurança Inteligente</h2><p class="small muted">Detecção assistida de padrões invulgares na actividade administrativa da plataforma.</p></div><span class="status">Piloto explicável</span></div><div id="nationalSecurityNotice" class="notice">Aguardando dados autorizados.</div><div id="nationalSecuritySignals"></div><p class="small muted">As regras actuais analisam apenas os últimos 50 eventos administrativos devolvidos pelo serviço central. São sinais para revisão humana, não prova de intrusão nem um modelo de IA treinado. Não bloqueiam contas, não alteram permissões e não consultam processos clínicos.</p></div>'+
  '<div class="panel"><h2>Auditoria das operações nacionais</h2><div id="nationalAdminEvents" class="table-wrap"><div class="empty">Sem dados carregados.</div></div></div>';
 }
 function signals(events){
  const now=Date.now(),recent=(events||[]).filter(e=>{const t=Date.parse(e.created_at||'');return Number.isFinite(t)&&now-t<=86400000&&now>=t;});
  const actors=new Map();
  recent.forEach(e=>{const k=e.actor_user_id||'actor-unknown';if(!actors.has(k))actors.set(k,{count:0,orgs:new Set(),actions:new Map()});const x=actors.get(k);x.count++;if(e.organization_id)x.orgs.add(e.organization_id);const a=e.action_code||'unknown';x.actions.set(a,(x.actions.get(a)||0)+1);});
  const out=[];
  for(const [id,x] of actors){
   if(x.count>=10)out.push({level:'warn',title:'Volume administrativo elevado',detail:x.count+' operações nas últimas 24 horas por um mesmo operador. Confirmar se a actividade corresponde a trabalho autorizado.'});
   if(x.orgs.size>=5)out.push({level:'warn',title:'Actividade distribuída por várias instituições',detail:'O mesmo operador actuou em '+x.orgs.size+' instituições nas últimas 24 horas. Rever o âmbito e a autorização das operações.'});
   const repeated=[...x.actions.entries()].filter(([,n])=>n>=6);
   if(repeated.length)out.push({level:'warn',title:'Repetição de uma operação administrativa',detail:'Uma mesma categoria de operação foi registada '+repeated.reduce((m,[,n])=>Math.max(m,n),0)+' vezes no período. Confirmar se não existe repetição acidental.'});
  }
  return out;
 }
 function paint(data){
  const orgs=data.organizations||[],plans=data.plans||[],events=data.recent_events||[];
  const totalFacilities=orgs.reduce((n,o)=>n+Number(o.active_facilities||0),0),totalUsers=orgs.reduce((n,o)=>n+Number(o.active_users||0),0),active=orgs.filter(o=>o.subscription_status==='active').length;
  const k=A().$('nationalAdminKpis');if(k)k.innerHTML=A().stat('Instituições registadas',fmt(orgs.length),'Registo central')+A().stat('Unidades activas',fmt(totalFacilities),'Contagem por instituição')+A().stat('Utilizadores activos',fmt(totalUsers),'Associações activas')+A().stat('Contratos activos',fmt(active),'Subscrições em vigor');
  const rows=orgs.map(o=>'<tr><td><strong>'+esc(o.display_name||o.legal_name||o.slug)+'</strong><div class="small muted">'+esc(o.slug||'')+'</div></td><td>'+esc(o.country_code||'—')+'</td><td>'+esc(o.subscription_status||'pending_contract')+'</td><td>'+esc((plans.find(p=>p.plan_code===o.plan_code)||{}).display_name||o.plan_code||'—')+'</td><td>'+fmt(o.active_users)+'</td><td>'+fmt(o.active_facilities)+'</td><td>'+fmt(o.active_devices)+'</td></tr>').join('');
  const host=A().$('nationalAdminOrganizations');if(host)host.innerHTML='<table><thead><tr><th>Instituição</th><th>País</th><th>Contrato</th><th>Plano</th><th>Utilizadores</th><th>Unidades</th><th>Dispositivos</th></tr></thead><tbody>'+(rows||'<tr><td colspan="7" class="empty">Sem instituições registadas.</td></tr>')+'</tbody></table>';
  const sig=signals(events),sh=A().$('nationalSecuritySignals');if(sh)sh.innerHTML=sig.length?sig.map(s=>'<div class="notice '+s.level+'"><strong>'+esc(s.title)+'</strong><div>'+esc(s.detail)+'</div><div class="small muted">Sinal heurístico · requer validação humana</div></div>').join(''):'<div class="notice">Não foram encontrados padrões que ultrapassem os limiares heurísticos actuais nos últimos 50 eventos administrativos devolvidos. Isto não equivale a uma certificação de segurança.</div>';
  const ns=A().$('nationalSecurityNotice');if(ns){ns.className='notice';ns.textContent='Análise concluída sobre '+events.length+' eventos administrativos recentes; janela heurística de 24 horas.';}
  const eh=A().$('nationalAdminEvents');if(eh)eh.innerHTML=events.length?'<table><thead><tr><th>Data</th><th>Operação</th><th>Instituição</th><th>Nota</th></tr></thead><tbody>'+events.map(e=>'<tr><td>'+esc(date(e.created_at))+'</td><td>'+esc(e.action_code||'—')+'</td><td>'+esc(orgs.find(o=>o.organization_id===e.organization_id)?.display_name||'—')+'</td><td>'+esc(e.note||'—')+'</td></tr>').join('')+'</tbody></table>':'<div class="empty">Sem operações administrativas registadas.</div>';
  const notice=A().$('nationalAdminNotice');if(notice){notice.className='notice';notice.textContent='Acesso autorizado pelo serviço central. Os indicadores representam apenas dados devolvidos pelo RPC administrativo; não representam toda a actividade clínica nacional.';}
 }
 async function load(){
  if(state.loading)return;state.loading=true;
  const notice=A().$('nationalAdminNotice');if(notice){notice.className='notice';notice.textContent='A validar autorização e a carregar indicadores nacionais…';}
  try{
   const {data,error}=await A().supabase.schema('core').rpc('api_platform_admin_overview');
   if(error)throw error;
   state.data=data||{};paint(state.data);
  }catch(err){
   const denied=/PLATFORM_ADMIN_REQUIRED|42501|permission/i.test(String(err.message||'')+' '+String(err.code||''));
   if(notice){notice.className='notice '+(denied?'warn':'error');notice.textContent=denied?'Acesso reservado: esta conta não está autorizada como administradora nacional da plataforma.':'Não foi possível carregar o painel nacional: '+String(err.message||'erro de ligação');}
   const k=A().$('nationalAdminKpis');if(k)k.innerHTML='';
   const host=A().$('nationalAdminOrganizations');if(host)host.innerHTML='<div class="empty">Dados indisponíveis ou acesso não autorizado.</div>';
   const sh=A().$('nationalSecuritySignals');if(sh)sh.innerHTML='<div class="notice warn">A análise inteligente está bloqueada até existir autorização administrativa válida.</div>';
   throw err;
  }finally{state.loading=false;}
 }
 function bind(){const b=A().$('nationalAdminRefresh');if(b&&b.dataset.bound!=='1'){b.dataset.bound='1';b.addEventListener('click',()=>load().catch(()=>{}));}}
 window.NOVA_NationalAdminModule={render,load,bind};
})();