(()=>{
const A=window.NOVA_ERP_API;if(!A)throw new Error('NOVA ERP bridge indisponível.');
const $=A.$,esc=A.esc,toast=A.toast,pageHead=A.pageHead,stat=A.stat,org=()=>A.org();
let d={patients:[],facilities:[],departments:[],professionals:[],plans:[],sessions:[],episodes:[],visits:[]};
const opt=(rows,placeholder,fn)=>'<option value="">'+placeholder+'</option>'+rows.map(fn).join('');
const patientLabel=p=>(p.patient_number||'Sem número')+' · '+(p.full_name||'Utente');
const patientOptions=()=>opt(d.patients,'Pesquisar/seleccionar utente',p=>'<option value="'+esc(p.id)+'">'+esc(patientLabel(p))+'</option>');
const facilityOptions=()=>opt(d.facilities,'Seleccione a unidade',x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>');
const departmentOptions=()=>opt(d.departments,'Seleccione o departamento',x=>'<option value="'+esc(x.id)+'" data-facility="'+esc(x.facility_id||'')+'">'+esc(x.name)+'</option>');
const professionalOptions=()=>opt(d.professionals,'Por atribuir',x=>'<option value="'+esc(x.id)+'">'+esc(x.full_name)+' · '+esc(x.specialty||x.professional_type||'Profissional')+'</option>');
const when=v=>v?new Date(v).toLocaleString('pt-AO'):'—';
function renderRehab(){
return pageHead('Reabilitação','Planos individualizados, sessões terapêuticas e acompanhamento funcional.')+
'<div class="notice">Registo de apoio à reabilitação. Os objectivos, intervenções, frequência e critérios de alta devem ser definidos e validados pelo profissional habilitado. O sistema não prescreve tratamentos automaticamente.</div>'+
'<div class="grid" id="rehabStats">'+stat('Planos activos','—','Acompanhamento')+stat('Sessões agendadas','—','Agenda')+stat('Sessões concluídas','—','Histórico')+'</div>'+
'<section class="panel"><div class="panel-head"><div><h2>Novo plano de reabilitação</h2><p class="small muted">Associado ao processo do utente e à unidade/departamento responsáveis.</p></div><button type="button" class="btn btn-outline" id="rehabRefresh">Actualizar</button></div>'+
'<form id="rehabPlanForm"><div class="form-grid"><div class="field wide"><label>Utente *</label><select id="rehabPatient" required>'+patientOptions()+'</select></div><div class="field"><label>Unidade *</label><select id="rehabFacility" required>'+facilityOptions()+'</select></div><div class="field"><label>Departamento *</label><select id="rehabDepartment" required>'+departmentOptions()+'</select></div><div class="field"><label>Profissional responsável</label><select id="rehabProfessional">'+professionalOptions()+'</select></div><div class="field"><label>Número do plano *</label><input id="rehabNumber" required maxlength="50" placeholder="REAB-2026-0001"></div><div class="field wide"><label>Motivo do encaminhamento *</label><textarea id="rehabReason" required maxlength="2000" rows="2"></textarea></div><div class="field wide"><label>Avaliação funcional inicial</label><textarea id="rehabAssessment" maxlength="4000" rows="3"></textarea></div><div class="field wide"><label>Objectivos terapêuticos</label><textarea id="rehabGoals" maxlength="4000" rows="3" placeholder="Descreva objectivos mensuráveis, um por linha"></textarea></div><div class="field"><label>Frequência planeada</label><input id="rehabFrequency" maxlength="120" placeholder="Ex.: 2 sessões por semana"></div><div class="field"><label>Data de início *</label><input id="rehabStart" type="date" required value="2026-12-03"></div><div class="field"><label>Data de revisão</label><input id="rehabReview" type="date"></div><div class="field wide"><label>Precauções / limitações</label><textarea id="rehabPrecautions" maxlength="2000" rows="2"></textarea></div></div><button class="btn btn-primary" type="submit">Guardar plano</button></form></section>'+
'<section class="panel"><h2>Agendar sessão terapêutica</h2><form id="rehabSessionForm"><div class="form-grid"><div class="field wide"><label>Plano activo *</label><select id="rehabSessionPlan" required></select></div><div class="field"><label>Profissional</label><select id="rehabSessionProfessional">'+professionalOptions()+'</select></div><div class="field"><label>Tipo de sessão *</label><select id="rehabSessionType" required><option value="physiotherapy">Fisioterapia</option><option value="occupational_therapy">Terapia ocupacional</option><option value="speech_therapy">Terapia da fala</option><option value="motor_rehabilitation">Reabilitação motora</option><option value="respiratory_rehabilitation">Reabilitação respiratória</option><option value="other">Outra intervenção</option></select></div><div class="field"><label>Data e hora *</label><input id="rehabSessionDate" type="datetime-local" required></div></div><button class="btn btn-primary" type="submit">Agendar sessão</button></form></section>'+
'<section class="panel"><h2>Planos e sessões</h2><div id="rehabRecords"><div class="empty">A carregar dados…</div></div></section>';
}
function renderHomeCare(){
return pageHead('Cuidados domiciliários','Gestão de episódios, equipas móveis, visitas e continuidade assistencial.')+
'<div class="notice">O módulo organiza visitas e registos domiciliários. A avaliação de risco, plano assistencial e decisões clínicas são da responsabilidade dos profissionais habilitados. Não substitui os protocolos de urgência nem os serviços de emergência.</div>'+
'<div class="grid" id="homeStats">'+stat('Episódios activos','—','Acompanhamento')+stat('Visitas agendadas','—','Agenda')+stat('Visitas concluídas','—','Histórico')+'</div>'+
'<section class="panel"><div class="panel-head"><div><h2>Novo episódio domiciliário</h2><p class="small muted">Registe o encaminhamento, morada e plano de cuidados.</p></div><button type="button" class="btn btn-outline" id="homeRefresh">Actualizar</button></div>'+
'<form id="homeEpisodeForm"><div class="form-grid"><div class="field wide"><label>Utente *</label><select id="homePatient" required>'+patientOptions()+'</select></div><div class="field"><label>Unidade de referência *</label><select id="homeFacility" required>'+facilityOptions()+'</select></div><div class="field"><label>Departamento *</label><select id="homeDepartment" required>'+departmentOptions()+'</select></div><div class="field"><label>Profissional responsável</label><select id="homeProfessional">'+professionalOptions()+'</select></div><div class="field"><label>Número do episódio *</label><input id="homeNumber" required maxlength="50" placeholder="DOM-2026-0001"></div><div class="field wide"><label>Motivo do encaminhamento *</label><textarea id="homeReason" required maxlength="2000" rows="2"></textarea></div><div class="field"><label>Morada / localização *</label><input id="homeAddress" required maxlength="500"></div><div class="field"><label>Contacto de emergência</label><input id="homeEmergencyName" maxlength="160"></div><div class="field"><label>Telefone de emergência</label><input id="homeEmergencyPhone" maxlength="40"></div><div class="field wide"><label>Instruções de acesso</label><textarea id="homeAccess" maxlength="1000" rows="2"></textarea></div><div class="field wide"><label>Plano de cuidados</label><textarea id="homeCarePlan" maxlength="4000" rows="3"></textarea></div><div class="field wide"><label>Riscos / alertas relevantes</label><textarea id="homeRisk" maxlength="2000" rows="2"></textarea></div><div class="field"><label>Data de início *</label><input id="homeStart" type="date" required value="2026-12-03"></div><div class="field"><label>Data de revisão</label><input id="homeReview" type="date"></div></div><button class="btn btn-primary" type="submit">Guardar episódio</button></form></section>'+
'<section class="panel"><h2>Agendar visita domiciliária</h2><form id="homeVisitForm"><div class="form-grid"><div class="field wide"><label>Episódio activo *</label><select id="homeVisitEpisode" required></select></div><div class="field"><label>Profissional</label><select id="homeVisitProfessional">'+professionalOptions()+'</select></div><div class="field"><label>Tipo de visita *</label><select id="homeVisitType" required><option value="nursing">Enfermagem</option><option value="medical">Avaliação médica</option><option value="rehabilitation">Reabilitação</option><option value="wound_care">Tratamento de feridas</option><option value="follow_up">Seguimento</option><option value="other">Outra</option></select></div><div class="field"><label>Data e hora *</label><input id="homeVisitDate" type="datetime-local" required></div></div><button class="btn btn-primary" type="submit">Agendar visita</button></form></section>'+
'<section class="panel"><h2>Episódios e visitas</h2><div id="homeRecords"><div class="empty">A carregar dados…</div></div></section>';
}
function render(code){return code==='rehabilitation'?renderRehab():renderHomeCare();}
async function load(code){
 const [p,f,dp,pr]=await Promise.all([
 A.supabase.schema('patient').from('records').select('id,patient_number,full_name,birth_date').eq('organization_id',org()).order('full_name').limit(1000),
 A.supabase.schema('core').from('facilities').select('id,name').eq('organization_id',org()).order('name'),
 A.supabase.schema('core').from('departments').select('id,name,facility_id').eq('organization_id',org()).order('name'),
 A.supabase.schema('hospital').from('professionals').select('id,full_name,professional_type,specialty,facility_id,department_id').eq('organization_id',org()).eq('status','active').order('full_name').limit(500)
 ]);
 for(const x of [p,f,dp,pr])if(x.error)throw x.error;
 d.patients=p.data||[];d.facilities=f.data||[];d.departments=dp.data||[];d.professionals=pr.data||[];
 if(code==='rehabilitation'){
  const [plans,sessions]=await Promise.all([
   A.supabase.schema('hospital').from('rehabilitation_plans').select('*').eq('organization_id',org()).order('created_at',{ascending:false}).limit(500),
   A.supabase.schema('hospital').from('rehabilitation_sessions').select('*').eq('organization_id',org()).order('scheduled_at',{ascending:false}).limit(500)
  ]);
  if(plans.error)throw plans.error;if(sessions.error)throw sessions.error;d.plans=plans.data||[];d.sessions=sessions.data||[];
  $('rehabPatient').innerHTML=patientOptions();$('rehabFacility').innerHTML=facilityOptions();$('rehabDepartment').innerHTML=departmentOptions();$('rehabProfessional').innerHTML=professionalOptions();$('rehabSessionProfessional').innerHTML=professionalOptions();
  $('rehabSessionPlan').innerHTML=opt(d.plans.filter(x=>x.status==='active'),'Seleccione plano',x=>'<option value="'+esc(x.id)+'">'+esc(x.plan_number)+' · '+esc(patientLabel(d.patients.find(p=>p.id===x.patient_id)||{}))+'</option>');
  $('rehabStats').innerHTML=stat('Planos activos',d.plans.filter(x=>x.status==='active').length,'Acompanhamento')+stat('Sessões agendadas',d.sessions.filter(x=>x.status==='scheduled').length,'Agenda')+stat('Sessões concluídas',d.sessions.filter(x=>x.status==='completed').length,'Histórico');
  $('rehabRecords').innerHTML=d.plans.length?d.plans.map(x=>'<article class="panel"><div class="panel-head"><div><b>'+esc(x.plan_number)+'</b><div class="small muted">'+esc(patientLabel(d.patients.find(p=>p.id===x.patient_id)||{}))+' · Início '+esc(x.start_date)+'</div></div><span class="status">'+esc(x.status)+'</span></div><p>'+esc(x.referral_reason)+'</p><p class="small muted">'+d.sessions.filter(s=>s.plan_id===x.id).length+' sessão(ões) associadas</p></article>').join(''):'<div class="empty">Ainda não existem planos de reabilitação.</div>';
 }else{
  const [episodes,visits]=await Promise.all([
   A.supabase.schema('hospital').from('home_care_episodes').select('*').eq('organization_id',org()).order('created_at',{ascending:false}).limit(500),
   A.supabase.schema('hospital').from('home_care_visits').select('*').eq('organization_id',org()).order('scheduled_at',{ascending:false}).limit(500)
  ]);
  if(episodes.error)throw episodes.error;if(visits.error)throw visits.error;d.episodes=episodes.data||[];d.visits=visits.data||[];
  $('homePatient').innerHTML=patientOptions();$('homeFacility').innerHTML=facilityOptions();$('homeDepartment').innerHTML=departmentOptions();$('homeProfessional').innerHTML=professionalOptions();$('homeVisitProfessional').innerHTML=professionalOptions();
  $('homeVisitEpisode').innerHTML=opt(d.episodes.filter(x=>x.status==='active'),'Seleccione episódio',x=>'<option value="'+esc(x.id)+'">'+esc(x.episode_number)+' · '+esc(patientLabel(d.patients.find(p=>p.id===x.patient_id)||{}))+'</option>');
  $('homeStats').innerHTML=stat('Episódios activos',d.episodes.filter(x=>x.status==='active').length,'Acompanhamento')+stat('Visitas agendadas',d.visits.filter(x=>x.status==='scheduled').length,'Agenda')+stat('Visitas concluídas',d.visits.filter(x=>x.status==='completed').length,'Histórico');
  $('homeRecords').innerHTML=d.episodes.length?d.episodes.map(x=>'<article class="panel"><div class="panel-head"><div><b>'+esc(x.episode_number)+'</b><div class="small muted">'+esc(patientLabel(d.patients.find(p=>p.id===x.patient_id)||{}))+' · Início '+esc(x.start_date)+'</div></div><span class="status">'+esc(x.status)+'</span></div><p>'+esc(x.referral_reason)+'</p><p class="small muted">'+d.visits.filter(v=>v.episode_id===x.id).length+' visita(s) associada(s)</p></article>').join(''):'<div class="empty">Ainda não existem episódios domiciliários.</div>';
 }
}
async function submitPlan(e){
 e.preventDefault();const payload={organization_id:org(),facility_id:$('rehabFacility').value,department_id:$('rehabDepartment').value,patient_id:$('rehabPatient').value,responsible_professional_id:$('rehabProfessional').value||null,plan_number:$('rehabNumber').value.trim(),referral_reason:$('rehabReason').value.trim(),functional_assessment:$('rehabAssessment').value.trim()||null,goals:$('rehabGoals').value.split('\n').map(x=>x.trim()).filter(Boolean),planned_frequency:$('rehabFrequency').value.trim()||null,start_date:$('rehabStart').value,review_date:$('rehabReview').value||null,precautions:$('rehabPrecautions').value.trim()||null,created_by:A.currentUser.id};
 if(d.departments.find(x=>x.id===payload.department_id)?.facility_id!==payload.facility_id)throw new Error('O departamento seleccionado não pertence à unidade indicada.');
 const r=await A.supabase.schema('hospital').from('rehabilitation_plans').insert(payload);if(r.error)throw r.error;$('rehabPlanForm').reset();toast('Plano de reabilitação registado.');await load('rehabilitation');
}
async function submitSession(e){
 e.preventDefault();const plan=d.plans.find(x=>x.id===$('rehabSessionPlan').value);if(!plan)throw new Error('Seleccione um plano activo.');
 const r=await A.supabase.schema('hospital').from('rehabilitation_sessions').insert({organization_id:org(),facility_id:plan.facility_id,department_id:plan.department_id,plan_id:plan.id,patient_id:plan.patient_id,professional_id:$('rehabSessionProfessional').value||null,scheduled_at:new Date($('rehabSessionDate').value).toISOString(),session_type:$('rehabSessionType').value,created_by:A.currentUser.id});
 if(r.error)throw r.error;$('rehabSessionForm').reset();toast('Sessão agendada.');await load('rehabilitation');
}
async function submitEpisode(e){
 e.preventDefault();const facility=$('homeFacility').value,department=$('homeDepartment').value;if(d.departments.find(x=>x.id===department)?.facility_id!==facility)throw new Error('O departamento seleccionado não pertence à unidade indicada.');
 const payload={organization_id:org(),facility_id:facility,department_id:department,patient_id:$('homePatient').value,responsible_professional_id:$('homeProfessional').value||null,episode_number:$('homeNumber').value.trim(),referral_reason:$('homeReason').value.trim(),home_address:{address_line:$('homeAddress').value.trim()},emergency_contact_name:$('homeEmergencyName').value.trim()||null,emergency_contact_phone:$('homeEmergencyPhone').value.trim()||null,access_instructions:$('homeAccess').value.trim()||null,care_plan:$('homeCarePlan').value.trim()||null,risk_notes:$('homeRisk').value.trim()||null,start_date:$('homeStart').value,review_date:$('homeReview').value||null,created_by:A.currentUser.id};
 const r=await A.supabase.schema('hospital').from('home_care_episodes').insert(payload);if(r.error)throw r.error;$('homeEpisodeForm').reset();toast('Episódio domiciliário registado.');await load('home_care');
}
async function submitVisit(e){
 e.preventDefault();const ep=d.episodes.find(x=>x.id===$('homeVisitEpisode').value);if(!ep)throw new Error('Seleccione um episódio activo.');
 const r=await A.supabase.schema('hospital').from('home_care_visits').insert({organization_id:org(),facility_id:ep.facility_id,department_id:ep.department_id,episode_id:ep.id,patient_id:ep.patient_id,professional_id:$('homeVisitProfessional').value||null,scheduled_at:new Date($('homeVisitDate').value).toISOString(),visit_type:$('homeVisitType').value,created_by:A.currentUser.id});
 if(r.error)throw r.error;$('homeVisitForm').reset();toast('Visita domiciliária agendada.');await load('home_care');
}
function bind(code){
 const on=(id,ev,fn)=>$(id)?.addEventListener(ev,e=>fn(e).catch(err=>toast(err.message||'Falha na operação','error')));
 if(code==='rehabilitation'){on('rehabRefresh','click',()=>load(code));on('rehabPlanForm','submit',submitPlan);on('rehabSessionForm','submit',submitSession);}
 else{on('homeRefresh','click',()=>load(code));on('homeEpisodeForm','submit',submitEpisode);on('homeVisitForm','submit',submitVisit);}
}
window.NOVA_RehabHomeCareModule={render,load,bind};
})();