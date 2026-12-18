/* NOVA HOSPITAL ERP — Psicologia operacional; respeita RLS e permissões da organização. */
(function(){
'use strict';
const A=()=>window.NOVA_ERP_API, $=id=>document.getElementById(id), D=()=>A().supabase.schema('psychology'), O=()=>A().org(), U=()=>A().currentUser?.id||null;
const esc=v=>A().esc(v), toast=(m,t)=>A().toast(m,t), msg=e=>e?.message||'Operação não concluída.';
let pendingSessionId=null;
let S={clinics:[],patients:[],professionals:[],professionalClinics:[],professionalServices:[],services:[],templates:[],patient:null,history:[]};
function render(){return '<div class="panel" id="psyWorkspace">'+
'<div class="panel-head"><div><h2>Psicologia — área clínica</h2><p class="muted small">Processo psicológico, avaliações, planos, sessões, consentimentos e documentos.</p></div><button class="btn btn-outline" id="psyRefresh" type="button">Actualizar</button></div>'+
'<div id="psyStatus" class="notice info">A carregar configuração e permissões…</div>'+
'<section class="panel"><h3>Pesquisar utente</h3><div class="toolbar"><input id="psySearch" placeholder="Nome ou código do utente" style="flex:1"><button id="psySearchBtn" class="btn btn-primary" type="button">Pesquisar</button></div><div id="psyPatients" class="table-wrap"><div class="empty">Pesquise para abrir o processo.</div></div></section>'+
'<section id="psyRecord" class="hidden"><div class="panel-head"><div><h2 id="psyName">Processo psicológico</h2><p id="psyMeta" class="small muted"></p></div><span class="status">Utente seleccionado</span></div>'+
'<div class="form-grid">'+
'<form class="panel" id="psyAssessment"><h3>Avaliação psicológica</h3><label>Tipo de avaliação</label><select id="psyAssessmentType"><option value="initial">Inicial</option><option value="developmental">Desenvolvimento</option><option value="cognitive">Cognitiva</option><option value="behavioural">Comportamental</option><option value="emotional">Emocional</option><option value="follow_up">Reavaliação</option></select><label>Resultados e observações *</label><textarea id="psyFindings" rows="4" required maxlength="12000"></textarea><label>Recomendações</label><textarea id="psyRecommendations" rows="3" maxlength="6000"></textarea><button class="btn btn-primary">Guardar avaliação</button></form>'+
'<form class="panel" id="psyPlan"><h3>Plano de intervenção</h3><label>Título *</label><input id="psyPlanTitle" required maxlength="240"><label>Resumo clínico</label><textarea id="psyPlanSummary" rows="3"></textarea><label>Objectivos (um por linha) *</label><textarea id="psyGoals" rows="3" required></textarea><label>Estratégias (uma por linha)</label><textarea id="psyStrategies" rows="3"></textarea><label>Data de revisão</label><input id="psyReview" type="date"><button class="btn btn-primary">Guardar plano</button></form>'+
'<form class="panel" id="psySession"><h3>Registo de sessão</h3><label>Tipo</label><select id="psySessionType"><option value="individual">Individual / avaliação</option><option value="family">Familiar</option><option value="group">Grupo</option><option value="parent_guidance">Orientação parental</option><option value="multidisciplinary">Multidisciplinar</option></select><label>Início *</label><input id="psyStart" type="datetime-local" required><label>Fim</label><input id="psyEnd" type="datetime-local"><label>Nota clínica *</label><textarea id="psyNote" rows="4" required maxlength="12000"></textarea><label>Intervenções</label><textarea id="psyInterventions" rows="2"></textarea><label>Resposta à intervenção</label><textarea id="psyResponse" rows="2"></textarea><label>Orientações para a família</label><textarea id="psyHome" rows="2"></textarea><label>Próximos passos</label><textarea id="psyNext" rows="2"></textarea><button class="btn btn-primary">Guardar sessão e nota</button></form>'+
'<form class="panel" id="psyConsent"><h3>Consentimento</h3><label>Tipo</label><select id="psyConsentType"><option value="assessment">Avaliação psicológica</option><option value="intervention">Intervenção psicológica</option><option value="data_processing">Tratamento de dados</option><option value="family_contact">Contacto com família</option><option value="telehealth">Teleconsulta</option></select><label>Notas / referência</label><textarea id="psyConsentNotes" rows="3"></textarea><button class="btn btn-primary">Registar consentimento pendente</button></form>'+
'<section class="panel"><h3>Agendamento</h3><form id="psyAppointment"><label>Clínica</label><select id="psyClinic"></select><label>Serviço</label><select id="psyService"></select><label>Profissional</label><select id="psyProfessional"></select><label>Data e hora</label><input id="psyAppointmentStart" type="datetime-local"><label>Observações</label><input id="psyBookingNotes" maxlength="1000"><button class="btn btn-primary" id="psyBook">Marcar consulta</button><p id="psyBookInfo" class="small muted"></p></form></section></div>'+
'<section class="panel"><div class="panel-head"><h3>Histórico psicológico</h3><button id="psyHistoryRefresh" type="button" class="btn btn-outline small">Actualizar</button></div><div id="psyHistory" class="table-wrap"><div class="empty">A carregar histórico…</div></div></section>'+
'<section class="panel"><h3>Motor documental institucional</h3><p class="small muted">Emissão através do motor documental partilhado, com arquivo e PDF.</p><div id="psyDocs" class="module-grid"></div><p id="psyDocStatus" class="small muted" aria-live="polite"></p></section></section></div>'}
function lines(v){return String(v||'').split(/\r?\n/).map(x=>x.trim()).filter(Boolean)}
function cid(){return $('psyClinic')?.value||S.patient?.clinic_id||S.clinics[0]?.id||null}
function status(t){$('psyStatus').className='notice '+(t?'warn':'info');$('psyStatus').textContent='Configuração: '+S.clinics.length+' clínica(s), '+S.patients.length+' utente(s), '+S.professionals.length+' profissional(is) activo(s), '+S.services.length+' serviço(s), '+S.templates.length+' modelo(s) documental(is). '+(t||(!S.professionals.length?'O agendamento está bloqueado até existir profissional activo e associado.':'Operações sujeitas às permissões e validações do servidor.'))}
async function load(){
if(!$('psyWorkspace'))return;
const q=await Promise.all([
D().from('clinics').select('id,name,clinic_code,operating_mode').eq('organization_id',O()).eq('status','active').order('name'),
D().from('patients').select('id,master_patient_id,clinic_id,patient_code,full_name,preferred_name,birth_date,status').eq('organization_id',O()).eq('status','active').order('full_name').limit(100),
D().from('professionals').select('id,user_id,full_name,professional_type,status').eq('organization_id',O()).eq('status','active').order('full_name'),
D().from('services').select('id,clinic_id,name,duration_minutes').eq('organization_id',O()).eq('status','active').order('name'),
A().supabase.schema('documents').from('document_templates').select('document_code,display_name,template_config,enabled').eq('organization_id',O()).eq('enabled',true).order('display_name'),
D().from('professional_clinics').select('professional_id,clinic_id').eq('organization_id',O()).eq('status','active'),
D().from('professional_services').select('professional_id,clinic_id,service_id').eq('organization_id',O()).eq('status','active')
]);
for(const i of [0,1,2,3,5,6])if(q[i].error)throw q[i].error;
S.clinics=q[0].data||[];S.patients=q[1].data||[];S.professionals=q[2].data||[];S.services=q[3].data||[];S.professionalClinics=q[5].data||[];S.professionalServices=q[6].data||[];
S.templates=q[4].error?[]:(q[4].data||[]).filter(x=>x.template_config?.module_key==='psychology'||/PSICOLOG/i.test(x.document_code+' '+x.display_name));
status(q[4].error?'Catálogo documental sem acesso de leitura.':'');
fillOptions();renderPatients(S.patients);renderDocs();
if(S.patient){const p=S.patients.find(x=>x.id===S.patient.id);if(p)await select(p);else S.patient=null}
}
function fillOptions(){
if(!$('psyClinic'))return;
$('psyClinic').innerHTML=S.clinics.map(x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>').join('')||'<option value="">Sem clínica activa</option>';
if(S.patient?.clinic_id&&S.clinics.some(x=>x.id===S.patient.clinic_id))$('psyClinic').value=S.patient.clinic_id;
const c=cid();
const serviceOptions=S.services.filter(x=>x.clinic_id===c);
$('psyService').innerHTML=serviceOptions.map(x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+' · '+x.duration_minutes+' min</option>').join('')||'<option value="">Sem serviço activo</option>';
const serviceId=$('psyService').value||serviceOptions[0]?.id;
const eligible=S.professionals.filter(p=>S.professionalClinics.some(a=>a.professional_id===p.id&&a.clinic_id===c)&&S.professionalServices.some(a=>a.professional_id===p.id&&a.clinic_id===c&&a.service_id===serviceId));
$('psyProfessional').innerHTML=eligible.map(x=>'<option value="'+esc(x.id)+'">'+esc(x.full_name)+' · '+esc(x.professional_type)+'</option>').join('')||'<option value="">Sem profissional elegível</option>';
const b=$('psyBook');if(b)b.disabled=!S.patient||!eligible.length||!serviceId;
$('psyBookInfo').textContent=b.disabled?'Para agendar, associe um profissional activo à clínica e ao serviço seleccionado.':'A disponibilidade e conflitos serão verificados antes da marcação.';
}
function renderPatients(rows){
const h=$('psyPatients');h.innerHTML=rows.length?'<table><thead><tr><th>Código</th><th>Utente</th><th>Nascimento</th><th></th></tr></thead><tbody>'+rows.map(p=>'<tr><td>'+esc(p.patient_code)+'</td><td>'+esc(p.preferred_name||p.full_name)+'</td><td>'+esc(p.birth_date||'—')+'</td><td><button class="btn btn-outline small" type="button" data-psy-open="'+esc(p.id)+'">Abrir processo</button></td></tr>').join('')+'</tbody></table>':'<div class="empty">Sem utentes disponíveis com as permissões actuais.</div>';
h.querySelectorAll('[data-psy-open]').forEach(b=>b.addEventListener('click',()=>select(rows.find(p=>p.id===b.dataset.psyOpen)).catch(e=>toast(msg(e),'error'))));
}
async function search(){const v=$('psySearch').value.trim();if(v.length<2)throw new Error('Introduza pelo menos dois caracteres.');const pattern='%'+v.replace(/[%,]/g,'')+'%';const base=()=>D().from('patients').select('id,master_patient_id,clinic_id,patient_code,full_name,preferred_name,birth_date,status').eq('organization_id',O()).eq('status','active');const rs=await Promise.all([base().ilike('full_name',pattern).limit(50),base().ilike('preferred_name',pattern).limit(50),base().ilike('patient_code',pattern).limit(50)]);for(const r of rs)if(r.error)throw r.error;const map=new Map();rs.forEach(r=>(r.data||[]).forEach(p=>map.set(p.id,p)));renderPatients([...map.values()].sort((a,b)=>(a.full_name||'').localeCompare(b.full_name||'')))}
async function select(p){S.patient=p;$('psyRecord').classList.remove('hidden');$('psyName').textContent=p.preferred_name||p.full_name;$('psyMeta').textContent='Código '+(p.patient_code||'—')+' · Nascimento '+(p.birth_date||'—');fillOptions();await history()}
async function history(){
const id=S.patient.id,o=O(),h=$('psyHistory');h.innerHTML='<div class="empty">A consultar…</div>';
const q=await Promise.all([
D().from('assessments').select('id,assessment_type,assessed_on,status,findings').eq('organization_id',o).eq('patient_id',id).order('assessed_on',{ascending:false}).limit(25),
D().from('care_plans').select('id,title,status,start_date,review_date').eq('organization_id',o).eq('patient_id',id).order('created_at',{ascending:false}).limit(25),
D().from('sessions').select('id,session_type,started_at,ended_at,status').eq('organization_id',o).eq('patient_id',id).order('created_at',{ascending:false}).limit(25),
D().from('appointments').select('id,starts_at,status').eq('organization_id',o).eq('patient_id',id).order('starts_at',{ascending:false}).limit(25),
D().from('consents').select('id,consent_type,status,created_at').eq('organization_id',o).eq('patient_id',id).order('created_at',{ascending:false}).limit(25)
]);
for(let i=0;i<3;i++)if(q[i].error)throw q[i].error;
S.history=[];
(q[0].data||[]).forEach(x=>S.history.push({d:x.assessed_on,t:'Avaliação — '+x.assessment_type,s:x.status,detail:x.findings?.summary||'—'}));
(q[1].data||[]).forEach(x=>S.history.push({d:x.start_date,t:'Plano — '+x.title,s:x.status,detail:'Revisão '+(x.review_date||'—')}));
(q[2].data||[]).forEach(x=>S.history.push({d:x.started_at,t:'Sessão — '+x.session_type,s:x.status,detail:x.ended_at||'—'}));
(q[3].data||[]).forEach(x=>S.history.push({d:x.starts_at,t:'Marcação',s:x.status,detail:'Consulta'}));
(q[4].data||[]).forEach(x=>S.history.push({d:x.created_at,t:'Consentimento — '+x.consent_type,s:x.status,detail:'Registo'}));
S.history.sort((a,b)=>new Date(b.d||0)-new Date(a.d||0));
h.innerHTML=S.history.length?'<table><thead><tr><th>Data</th><th>Registo</th><th>Estado</th><th>Detalhe</th></tr></thead><tbody>'+S.history.map(x=>'<tr><td>'+esc(x.d||'—')+'</td><td>'+esc(x.t)+'</td><td>'+esc(x.s)+'</td><td>'+esc(x.detail)+'</td></tr>').join('')+'</tbody></table>':'<div class="empty">Ainda não existem registos para este utente.</div>';
}
async function saveAssessment(e){e.preventDefault();if(!S.patient)throw new Error('Seleccione um utente.');const r=await D().from('assessments').insert({organization_id:O(),patient_id:S.patient.id,clinic_id:cid(),assessment_type:$('psyAssessmentType').value,findings:{summary:$('psyFindings').value.trim()},recommendations:lines($('psyRecommendations').value),created_by:U()});if(r.error)throw r.error;$('psyAssessment').reset();toast('Avaliação guardada.');await history()}
async function savePlan(e){e.preventDefault();if(!S.patient)throw new Error('Seleccione um utente.');const r=await D().from('care_plans').insert({organization_id:O(),patient_id:S.patient.id,clinic_id:cid(),title:$('psyPlanTitle').value.trim(),clinical_summary:$('psyPlanSummary').value.trim()||null,goals:lines($('psyGoals').value),strategies:lines($('psyStrategies').value),review_date:$('psyReview').value||null,status:'draft',created_by:U()});if(r.error)throw r.error;$('psyPlan').reset();toast('Plano guardado em rascunho.');await history()}
async function saveSession(e){
 e.preventDefault();
 if(!S.patient)throw new Error('Seleccione um utente.');
 const start=$('psyStart').value,end=$('psyEnd').value;
 if(!start||(end&&new Date(end)<=new Date(start)))throw new Error('Verifique as datas da sessão.');
 const responsible=S.professionals.find(x=>x.user_id===U()&&x.status==='active');
 if(!responsible)throw new Error('A sua conta ainda não está associada a um profissional de Psicologia activo. Solicite a validação do registo profissional antes de criar sessões clínicas.');
 const clinicId=cid(),startedAt=new Date(start).toISOString(),endedAt=end?new Date(end).toISOString():null;
 if(!pendingSessionId)pendingSessionId=crypto.randomUUID();
 const button=e.submitter||$('psySession').querySelector('button[type="submit"],button:not([type])');
 if(button)button.disabled=true;
 try{
  const payload={
   p_session_id:pendingSessionId,p_organization_id:O(),p_patient_id:S.patient.id,p_clinic_id:clinicId,
   p_professional_id:responsible.id,p_session_type:$('psySessionType').value,
   p_started_at:startedAt,p_ended_at:endedAt,p_clinical_note:$('psyNote').value.trim(),
   p_interventions:lines($('psyInterventions').value),
   p_response_to_intervention:$('psyResponse').value.trim()||null,
   p_home_guidance:$('psyHome').value.trim()||null,
   p_next_steps:$('psyNext').value.trim()||null
  };
  const r=await D().rpc('create_session_with_note',payload);
  if(r.error)throw r.error;
  pendingSessionId=null;
  $('psySession').reset();
  toast(r.data?.status==='already_processed'?'Sessão e nota já estavam registadas.':'Sessão e nota clínica guardadas.');
  await history();
 }finally{if(button)button.disabled=false;}
}
async function saveConsent(e){e.preventDefault();if(!S.patient)throw new Error('Seleccione um utente.');const r=await D().from('consents').insert({organization_id:O(),patient_id:S.patient.id,consent_type:$('psyConsentType').value,status:'pending',notes:$('psyConsentNotes').value.trim()||null,recorded_by:U()});if(r.error)throw r.error;$('psyConsent').reset();toast('Consentimento registado como pendente.');await history()}
async function saveAppointment(e){e.preventDefault();if(!S.patient)throw new Error('Seleccione um utente.');const s=S.services.find(x=>x.id===$('psyService').value),p=$('psyProfessional').value,t=$('psyAppointmentStart').value;if(!s||!p||!t)throw new Error('Seleccione serviço, profissional e data/hora.');if(!S.professionalClinics.some(x=>x.professional_id===p&&x.clinic_id===s.clinic_id)||!S.professionalServices.some(x=>x.professional_id===p&&x.clinic_id===s.clinic_id&&x.service_id===s.id))throw new Error('O profissional não está associado à clínica e ao serviço seleccionados.');const a=new Date(t),b=new Date(a.getTime()+s.duration_minutes*60000);if(Number.isNaN(a.getTime())||a<=new Date())throw new Error('A data da marcação deve ser válida e futura.');const localDate=t.slice(0,10),localTime=t.slice(11,16),weekday=a.getDay();const av=await D().from('professional_availability').select('id,weekday,starts_at_local,ends_at_local,valid_from,valid_until').eq('organization_id',O()).eq('clinic_id',s.clinic_id).eq('professional_id',p).eq('status','active').eq('weekday',weekday).lte('valid_from',localDate).or('valid_until.is.null,valid_until.gte.'+localDate);if(av.error)throw av.error;const fits=(av.data||[]).some(x=>localTime>=String(x.starts_at_local).slice(0,5)&&new Date('2000-01-01T'+localTime+':00').getTime()+s.duration_minutes*60000<=new Date('2000-01-01T'+String(x.ends_at_local).slice(0,5)+':00').getTime());if(!fits)throw new Error('O horário não está incluído na disponibilidade activa do profissional.');const conflict=await D().from('appointments').select('id,status').eq('organization_id',O()).eq('professional_id',p).lt('starts_at',b.toISOString()).gt('ends_at',a.toISOString());if(conflict.error)throw conflict.error;if((conflict.data||[]).some(x=>!['cancelled','no_show'].includes(x.status)))throw new Error('O profissional já tem uma marcação nesse intervalo.');const r=await D().from('appointments').insert({organization_id:O(),clinic_id:s.clinic_id,patient_id:S.patient.id,service_id:s.id,professional_id:p,starts_at:a.toISOString(),ends_at:b.toISOString(),status:'scheduled',appointment_kind:'in_person',booking_notes:$('psyBookingNotes').value.trim()||null,created_by:U()});if(r.error)throw r.error;$('psyAppointment').reset();toast('Marcação registada.');await history();fillOptions()}
function renderDocs(){const h=$('psyDocs');h.innerHTML=S.templates.length?S.templates.map(t=>'<div class="module-card"><h3>'+esc(t.display_name)+'</h3><p class="small muted">'+esc(t.document_code)+'</p><button class="btn btn-outline small" type="button" data-psy-preview="'+esc(t.document_code)+'">Pré-visualizar</button> <button class="btn btn-primary small" type="button" data-psy-doc="'+esc(t.document_code)+'">Emitir e gerar PDF</button></div>').join(''):'<div class="empty">Sem modelos de Psicologia activos no catálogo documental.</div>';h.querySelectorAll('[data-psy-preview]').forEach(b=>b.addEventListener('click',()=>previewDoc(b.dataset.psyPreview).catch(e=>{ $('psyDocStatus').textContent=msg(e);toast(msg(e),'error')})));h.querySelectorAll('[data-psy-doc]').forEach(b=>b.addEventListener('click',()=>issueDoc(b.dataset.psyDoc).catch(e=>{ $('psyDocStatus').textContent=msg(e);toast(msg(e),'error')})))}
async function previewDoc(code){if(!S.patient)throw new Error('Seleccione um utente.');const t=S.templates.find(x=>x.document_code===code);if(!t)throw new Error('Modelo indisponível.');const now=new Date().toISOString();const content={document_title:t.display_name,origin_module:'psychology',patient_name:S.patient.full_name,patient_code:S.patient.patient_code,clinical_record_summary:S.history,notice:'PRÉ-VISUALIZAÇÃO — NÃO EMITIDO'};$('psyDocStatus').textContent='A preparar pré-visualização…';await A().printIssuedDocument({document_code:code,document_number:'RASCUNHO — NÃO EMITIDO',issued_at:now,content_snapshot:{document_name:t.display_name,issued_at:now,template_config:t.template_config||{},paper_size:'A4',orientation:'portrait',institution:{header_title:'Pré-visualização',footer_text:'RASCUNHO — NÃO EMITIDO'},content:content}});$('psyDocStatus').textContent='Pré-visualização aberta. O documento ainda não foi emitido nem arquivado.'}
async function issueDoc(code){if(!S.patient)throw new Error('Seleccione um utente.');const t=S.templates.find(x=>x.document_code===code);if(!t)throw new Error('Modelo indisponível.');$('psyDocStatus').textContent='A emitir e arquivar…';const content={document_title:t.display_name,origin_module:'psychology',patient_name:S.patient.full_name,patient_code:S.patient.patient_code,clinical_record_summary:S.history,notice:'Documento sujeito a validação e assinatura do profissional responsável.'};const d=await A().issueDocument({p_organization_id:O(),p_document_code:code,p_patient_id:S.patient.master_patient_id||S.patient.id,p_related_resource_type:'psychology',p_related_resource_id:null,p_content:content});$('psyDocStatus').textContent='Documento emitido e arquivado: '+d.document_number;await A().printIssuedDocument(d)}
function bind(){
if($('psySearchBtn'))$('psySearchBtn').addEventListener('click',()=>search().catch(e=>toast(msg(e),'error')));
if($('psySearch'))$('psySearch').addEventListener('keydown',e=>{if(e.key==='Enter'){e.preventDefault();search().catch(x=>toast(msg(x),'error'))}});
if($('psyRefresh'))$('psyRefresh').addEventListener('click',()=>load().catch(e=>toast(msg(e),'error')));
if($('psyHistoryRefresh'))$('psyHistoryRefresh').addEventListener('click',()=>history().catch(e=>toast(msg(e),'error')));
[['psyAssessment',saveAssessment],['psyPlan',savePlan],['psySession',saveSession],['psyConsent',saveConsent],['psyAppointment',saveAppointment]].forEach(x=>{if($(x[0]))$(x[0]).addEventListener('submit',e=>x[1](e).catch(z=>toast(msg(z),'error')))});
if($('psyClinic'))$('psyClinic').addEventListener('change',fillOptions);if($('psyService'))$('psyService').addEventListener('change',fillOptions)
}
window.NOVA_PsychologyModule={render:render,load:load,bind:bind};
})();