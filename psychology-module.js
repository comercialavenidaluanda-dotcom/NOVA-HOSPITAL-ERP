/* NOVA HOSPITAL ERP — Psicologia | OT-039A.1
 * Interface inicial de consulta. Todas as leituras são filtradas pela instituição
 * activa e permanecem sujeitas às políticas RLS do schema psychology.
 * Não lê notas clínicas, findings, recomendações ou documentos confidenciais.
 */
(function(){
 'use strict';
 const api=()=>window.NOVA_ERP_API;
 const esc=v=>api()?.esc?api().esc(v):String(v??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
 const date=v=>v?new Date(v).toLocaleDateString('pt-PT',{timeZone:'Africa/Luanda'}):'—';
 const dateTime=v=>v?new Date(v).toLocaleString('pt-PT',{timeZone:'Africa/Luanda'}):'—';
 const statusLabel=v=>({active:'Activo',inactive:'Inactivo',scheduled:'Agendada',confirmed:'Confirmada',checked_in:'Chegada registada',in_progress:'Em curso',completed:'Concluída',cancelled:'Cancelada',no_show:'Falta',draft:'Rascunho',pending:'Pendente',expired:'Expirado'}[v]||v||'—');
 function render(){
  return (api()?.pageHead?api().pageHead('Psicologia e Desenvolvimento','Gestão clínica integrada para crianças, adolescentes, adultos e famílias.'):'<section class="page-head"><h1>Psicologia e Desenvolvimento</h1></section>')+
  '<section class="grid dashboard-kpis" id="psyStats"><div class="stat"><div class="label">Clínicas</div><div class="value">—</div><div class="hint">A carregar</div></div><div class="stat"><div class="label">Pacientes</div><div class="value">—</div><div class="hint">A carregar</div></div><div class="stat"><div class="label">Marcações</div><div class="value">—</div><div class="hint">A carregar</div></div><div class="stat"><div class="label">Sessões</div><div class="value">—</div><div class="hint">A carregar</div></div></section>'+
  '<section class="panel"><div class="panel-head"><div><h2>Visão geral da Psicologia</h2><p class="small muted">Dados da instituição activa, consultados através das permissões já configuradas.</p></div><button class="btn btn-outline small" type="button" id="psyRefresh">Actualizar</button></div><div id="psyFeedback" class="notice">A validar o acesso ao módulo…</div></section>'+
  '<section class="panel"><div class="panel-head"><div><h2>Clínicas e serviços</h2><p class="small muted">Estrutura de atendimento e catálogo institucional.</p></div></div><div id="psyClinics" class="table-wrap"><div class="empty">A carregar clínicas…</div></div><div id="psyServices" class="table-wrap"></div></section>'+
  '<section class="panel"><div class="panel-head"><div><h2>Pacientes acompanhados</h2><p class="small muted">Lista limitada aos registos autorizados pela política RLS. As fichas centrais mantêm-se na área de Pacientes.</p></div><span id="psyPatientCount" class="status">—</span></div><div id="psyPatients" class="table-wrap"><div class="empty">A carregar pacientes…</div></div></section>'+
  '<section class="panel"><h2>Agenda de consultas</h2><div id="psyAppointments" class="table-wrap"><div class="empty">A carregar agenda…</div></div></section>'+
  '<section class="grid dashboard-charts"><section class="panel"><h2>Avaliações psicológicas</h2><div id="psyAssessments" class="table-wrap"><div class="empty">A carregar avaliações…</div></div></section><section class="panel"><h2>Planos de acompanhamento</h2><div id="psyCarePlans" class="table-wrap"><div class="empty">A carregar planos…</div></div></section></section>'+
  '<section class="panel"><h2>Sessões clínicas</h2><div id="psySessions" class="table-wrap"><div class="empty">A carregar sessões…</div></div></section>'+
  '<section class="panel"><h2>Consentimentos</h2><div id="psyConsents" class="table-wrap"><div class="empty">A carregar consentimentos…</div></div><p class="small muted">O conteúdo dos documentos e notas de consentimento não é apresentado nesta visão geral.</p></section>'+
  '<section class="notice warn">Esta primeira entrega é de consulta. A criação e edição de avaliações, planos, sessões, consentimentos e documentos será activada por fluxo próprio, depois de validar integralmente as permissões, as relações com o processo central e o motor documental.</section>';
 }
 async function query(table,columns,orgId){
  const client=api()?.supabase;
  if(!client)throw new Error('A sessão Supabase não está disponível.');
  const result=await client.schema('psychology').from(table).select(columns).eq('organization_id',orgId).limit(100);
  if(result.error)throw result.error;
  return result.data||[];
 }
 function table(rows,heads,renderRow,empty){
  if(!rows.length)return '<div class="empty">'+esc(empty||'Sem registos autorizados.')+'</div>';
  return '<div class="table-wrap"><table><thead><tr>'+heads.map(h=>'<th>'+esc(h)+'</th>').join('')+'</tr></thead><tbody>'+rows.map(renderRow).join('')+'</tbody></table></div>';
 }
 async function load(){
  const host=id=>document.getElementById(id),feedback=host('psyFeedback');
  if(!host('psyStats'))return;
  const organizationId=api()?.org?.();
  if(!organizationId){feedback.className='notice warn';feedback.textContent='Seleccione uma instituição para consultar o módulo de Psicologia.';return;}
  feedback.className='notice';feedback.textContent='A consultar os registos autorizados…';
  const specs=[
   ['clinics','id,clinic_code,name,operating_mode,status'],
   ['services','id,clinic_id,service_code,name,category,duration_minutes,currency,status'],
   ['patients','id,clinic_id,patient_code,full_name,preferred_name,birth_date,status,master_patient_id'],
   ['appointments','id,clinic_id,patient_id,service_id,professional_id,starts_at,ends_at,status,appointment_kind,room_label'],
   ['assessments','id,patient_id,assessment_type,assessed_on,status'],
   ['care_plans','id,patient_id,title,start_date,review_date,end_date,status'],
   ['sessions','id,patient_id,appointment_id,session_type,started_at,ended_at,status'],
   ['consents','id,patient_id,guardian_id,consent_type,status,signed_at,expires_at']
  ];
  const results=await Promise.allSettled(specs.map(([t,c])=>query(t,c,organizationId)));
  const data={};let denied=0;
  results.forEach((r,i)=>{const key=specs[i][0];if(r.status==='fulfilled')data[key]=r.value;else{data[key]=[];denied++;}});
  const [clinics,services,patients,appointments,assessments,plans,sessions,consents]=['clinics','services','patients','appointments','assessments','care_plans','sessions','consents'].map(k=>data[k]||[]);
  const patientNames=new Map(patients.map(p=>[p.id,p.preferred_name||p.full_name||'Paciente']));
  const clinicNames=new Map(clinics.map(c=>[c.id,c.name]));
  const serviceNames=new Map(services.map(s=>[s.id,s.name]));
  host('psyStats').innerHTML=[['Clínicas',clinics.length,'Unidades configuradas'],['Pacientes',patients.length,'Registos autorizados'],['Marcações',appointments.length,'Agenda consultada'],['Sessões',sessions.length,'Sessões registadas']].map(x=>'<div class="stat"><div class="label">'+x[0]+'</div><div class="value">'+x[1]+'</div><div class="hint">'+x[2]+'</div></div>').join('');
  host('psyClinics').innerHTML=table(clinics,['Código','Clínica','Modalidade','Estado'],c=>'<tr><td>'+esc(c.clinic_code)+'</td><td><strong>'+esc(c.name)+'</strong></td><td>'+esc(c.operating_mode)+'</td><td>'+esc(statusLabel(c.status))+'</td></tr>','Não existem clínicas visíveis nesta instituição.');
  host('psyServices').innerHTML=table(services,['Código','Serviço','Categoria','Duração','Estado'],s=>'<tr><td>'+esc(s.service_code)+'</td><td>'+esc(s.name)+'</td><td>'+esc(s.category)+'</td><td>'+esc(s.duration_minutes)+' min</td><td>'+esc(statusLabel(s.status))+'</td></tr>','Não existem serviços visíveis.');
  host('psyPatientCount').textContent=patients.length+' registo(s)';
  host('psyPatients').innerHTML=table(patients,['Código','Paciente','Nascimento','Clínica','Estado'],p=>'<tr><td>'+esc(p.patient_code)+'</td><td><strong>'+esc(p.preferred_name||p.full_name)+'</strong><div class="small muted">'+(p.master_patient_id?'Ligado ao processo central':'Ficha de Psicologia')+'</div></td><td>'+date(p.birth_date)+'</td><td>'+esc(clinicNames.get(p.clinic_id)||'—')+'</td><td>'+esc(statusLabel(p.status))+'</td></tr>','Não existem pacientes visíveis.');
  host('psyAppointments').innerHTML=table(appointments,['Data e hora','Paciente','Serviço','Clínica','Sala','Estado'],a=>'<tr><td>'+dateTime(a.starts_at)+'</td><td>'+esc(patientNames.get(a.patient_id)||'Paciente')+'</td><td>'+esc(serviceNames.get(a.service_id)||'—')+'</td><td>'+esc(clinicNames.get(a.clinic_id)||'—')+'</td><td>'+esc(a.room_label||'—')+'</td><td>'+esc(statusLabel(a.status))+'</td></tr>','Não existem marcações visíveis.');
  host('psyAssessments').innerHTML=table(assessments,['Data','Paciente','Tipo','Estado'],a=>'<tr><td>'+date(a.assessed_on)+'</td><td>'+esc(patientNames.get(a.patient_id)||'Paciente')+'</td><td>'+esc(a.assessment_type)+'</td><td>'+esc(statusLabel(a.status))+'</td></tr>','Não existem avaliações visíveis.');
  host('psyCarePlans').innerHTML=table(plans,['Plano','Paciente','Início','Revisão','Estado'],p=>'<tr><td>'+esc(p.title)+'</td><td>'+esc(patientNames.get(p.patient_id)||'Paciente')+'</td><td>'+date(p.start_date)+'</td><td>'+date(p.review_date)+'</td><td>'+esc(statusLabel(p.status))+'</td></tr>','Não existem planos visíveis.');
  host('psySessions').innerHTML=table(sessions,['Data','Paciente','Tipo','Estado'],s=>'<tr><td>'+dateTime(s.started_at)+'</td><td>'+esc(patientNames.get(s.patient_id)||'Paciente')+'</td><td>'+esc(s.session_type)+'</td><td>'+esc(statusLabel(s.status))+'</td></tr>','Não existem sessões visíveis.');
  host('psyConsents').innerHTML=table(consents,['Tipo','Paciente','Estado','Assinado em','Validade'],c=>'<tr><td>'+esc(c.consent_type)+'</td><td>'+esc(patientNames.get(c.patient_id)||'Paciente')+'</td><td>'+esc(statusLabel(c.status))+'</td><td>'+dateTime(c.signed_at)+'</td><td>'+date(c.expires_at)+'</td></tr>','Não existem consentimentos visíveis.');
  feedback.className=denied?'notice warn':'notice';
  feedback.textContent=denied?('Consulta parcial: '+denied+' área(s) não devolveram dados por falta de permissão, política RLS ou indisponibilidade. Os restantes dados foram apresentados sem contornar os controlos de acesso.'):'Ligação concluída. Os dados apresentados foram filtrados pela instituição activa e pelas políticas RLS.';
 }
 function bind(){
  const refresh=document.getElementById('psyRefresh');
  if(refresh&&!refresh.dataset.bound){refresh.dataset.bound='1';refresh.addEventListener('click',()=>load().catch(showError));}
  if(document.getElementById('psyStats'))load().catch(showError);
 }
 function showError(err){const out=document.getElementById('psyFeedback');if(out){out.className='notice error';out.textContent=err?.message||'Não foi possível carregar o módulo de Psicologia.';}}
 window.NOVA_PsychologyModule={render,bind,load};
})();
