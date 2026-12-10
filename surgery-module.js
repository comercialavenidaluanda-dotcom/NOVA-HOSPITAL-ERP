(()=>{
const A=window.NOVA_ERP_API;if(!A)throw new Error('NOVA ERP bridge indisponível.');
const $=A.$,esc=A.esc,toast=A.toast,pageHead=A.pageHead,stat=A.stat,org=()=>A.org();
/* NOVA HOSPITAL ERP · OT-005 · Bloco Operatório
   Incremento isolado e reversível. Usa a sessão Supabase e o âmbito institucional existentes. */
let surgeryWorkspaceData={theatres:[],admissions:[],professionals:[],cases:[],facilities:[],departments:[]};

function renderSurgeryWorkspace(){
 return pageHead('Cirurgia / Bloco Operatório','Programação cirúrgica, segurança peri-operatória e registo auditável.')+
 '<div class="notice">O módulo apoia o registo e a coordenação do acto cirúrgico. A decisão clínica, a validação do consentimento e a execução da checklist pertencem aos profissionais habilitados.</div>'+
 '<div class="grid" id="surgeryDashboard">'+stat('Processos cirúrgicos','—','Registos')+stat('Agendados','—','Programação')+stat('Em bloco','—','Em execução')+stat('Em recobro','—','Pós-operatório')+'</div>'+
 '<section class="panel"><div class="panel-head"><div><h2>Salas operatórias</h2><p class="small muted">Configure salas por unidade e departamento. A configuração não cria salas fictícias.</p></div><button class="btn btn-outline" type="button" id="surgeryRefresh">Actualizar</button></div>'+
 '<form id="surgeryTheatreForm"><div class="form-grid"><div class="field"><label>Unidade hospitalar *</label><select id="surgeryTheatreFacility" required></select></div><div class="field"><label>Departamento *</label><select id="surgeryTheatreDepartment" required></select></div><div class="field"><label>Código da sala *</label><input id="surgeryTheatreCode" required maxlength="30" placeholder="BO-01"></div><div class="field"><label>Nome da sala *</label><input id="surgeryTheatreName" required maxlength="120" placeholder="Bloco operatório 1"></div><div class="field"><label>Estado</label><select id="surgeryTheatreStatus"><option value="active">Activa</option><option value="maintenance">Em manutenção</option><option value="inactive">Inactiva</option></select></div></div><button class="btn btn-primary" type="submit">Registar sala operatória</button></form><div id="surgeryTheatreList" class="table-wrap"><div class="empty">A carregar salas…</div></div></section>'+
 '<section class="panel"><h2>Novo processo cirúrgico</h2><p class="small muted">A primeira fase associa o acto a um internamento activo. O agendamento só é confirmado quando existir sala e data/hora.</p><form id="surgeryCaseForm"><div class="form-grid"><div class="field"><label>Unidade hospitalar *</label><select id="surgeryFacility" required></select></div><div class="field"><label>Departamento cirúrgico *</label><select id="surgeryDepartment" required></select></div><div class="field wide"><label>Internamento activo *</label><select id="surgeryAdmission" required></select></div><div class="field wide"><label>Procedimento / intervenção *</label><input id="surgeryProcedure" required minlength="3" maxlength="240" placeholder="Designação do procedimento"></div><div class="field wide"><label>Indicação clínica *</label><textarea id="surgeryIndication" required minlength="3" maxlength="2000" rows="2"></textarea></div><div class="field"><label>Prioridade *</label><select id="surgeryUrgency"><option value="elective">Electiva</option><option value="urgent">Urgente</option><option value="emergency">Emergência</option></select></div><div class="field"><label>Sala operatória</label><select id="surgeryTheatre"><option value="">Por atribuir</option></select></div><div class="field"><label>Cirurgião</label><select id="surgerySurgeon"><option value="">Por atribuir</option></select></div><div class="field"><label>Anestesista</label><select id="surgeryAnesthetist"><option value="">Por atribuir</option></select></div><div class="field"><label>Tipo de anestesia</label><select id="surgeryAnesthesia"><option value="undecided">Por definir</option><option value="general">Geral</option><option value="regional">Regional</option><option value="local">Local</option><option value="sedation">Sedação</option><option value="none">Sem anestesia</option></select></div><div class="field"><label>Duração estimada (minutos)</label><input id="surgeryDuration" type="number" min="5" max="1440" step="5" placeholder="Ex.: 90"></div><div class="field"><label>Data e hora previstas</label><input id="surgeryScheduledAt" type="datetime-local"></div></div><button class="btn btn-primary" type="submit">Criar processo cirúrgico</button></form></section>'+
 '<section class="panel"><div class="panel-head"><div><h2>Programação e acompanhamento</h2><p class="small muted">Histórico de estados, checklist de segurança e notas peri-operatórias.</p></div><span class="status">Dados reais da instituição</span></div><div id="surgeryCaseList"><div class="empty">A carregar processos cirúrgicos…</div></div></section>';
}

async function loadSurgeryWorkspace(){
 const results=await Promise.all([
  A.supabase.schema('hospital').from('operating_theatres').select('id,facility_id,department_id,theatre_code,name,status').eq('organization_id',org()).order('theatre_code'),
  A.supabase.schema('hospital').from('inpatient_admissions').select('id,admission_number,patient_id,facility_id,department_id,status').eq('organization_id',org()).eq('status','admitted').order('admitted_at',{ascending:false}).limit(300),
  A.supabase.schema('hospital').from('professionals').select('id,full_name,professional_type,status,facility_id,department_id').eq('organization_id',org()).eq('status','active').in('professional_type',['physician','nurse']).order('full_name').limit(300),
  A.supabase.schema('hospital').from('surgical_cases').select('*').eq('organization_id',org()).order('created_at',{ascending:false}).limit(200),
  A.supabase.schema('core').from('facilities').select('id,name').eq('organization_id',org()).order('name'),
  A.supabase.schema('core').from('departments').select('id,name,facility_id').eq('organization_id',org()).order('name')
 ]);
 for(const r of results)if(r.error)throw r.error;
 surgeryWorkspaceData={theatres:results[0].data||[],admissions:results[1].data||[],professionals:results[2].data||[],cases:results[3].data||[],facilities:results[4].data||[],departments:results[5].data||[]};
 const opts=(rows,label,render)=>'<option value="">'+label+'</option>'+rows.map(render).join('');
 const fac=opts(surgeryWorkspaceData.facilities,'Seleccione a unidade',x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>');
 const dep=opts(surgeryWorkspaceData.departments,'Seleccione o departamento',x=>'<option value="'+esc(x.id)+'" data-facility="'+esc(x.facility_id||'')+'">'+esc(x.name)+'</option>');
 ['surgeryTheatreFacility','surgeryFacility'].forEach(id=>{if($(id))$(id).innerHTML=fac});
 ['surgeryTheatreDepartment','surgeryDepartment'].forEach(id=>{if($(id))$(id).innerHTML=dep});
 if($('surgeryAdmission'))$('surgeryAdmission').innerHTML=opts(surgeryWorkspaceData.admissions,'Seleccione o internamento',x=>'<option value="'+esc(x.id)+'" data-facility="'+esc(x.facility_id)+'" data-patient="'+esc(x.patient_id)+'">'+esc(x.admission_number)+' · Paciente '+esc(x.patient_id.slice(0,8))+'</option>');
 const doctors=opts(surgeryWorkspaceData.professionals.filter(x=>x.professional_type==='physician'),'Por atribuir',x=>'<option value="'+esc(x.id)+'">'+esc(x.full_name)+'</option>');
 ['surgerySurgeon','surgeryAnesthetist'].forEach(id=>{if($(id))$(id).innerHTML=doctors});
 renderSurgeryTheatreOptions();renderSurgeryTheatreList();renderSurgeryCases();
 const rows=surgeryWorkspaceData.cases;
 if($('surgeryDashboard'))$('surgeryDashboard').innerHTML=stat('Processos cirúrgicos',rows.length,'Registos')+stat('Agendados',rows.filter(x=>['scheduled','preop'].includes(x.status)).length,'Programação')+stat('Em bloco',rows.filter(x=>x.status==='in_progress').length,'Em execução')+stat('Em recobro',rows.filter(x=>x.status==='recovery').length,'Pós-operatório');
}

function renderSurgeryTheatreOptions(){
 const facility=$('surgeryFacility')?.value,department=$('surgeryDepartment')?.value,select=$('surgeryTheatre');if(!select)return;
 const rows=surgeryWorkspaceData.theatres.filter(x=>x.status==='active'&&(!facility||x.facility_id===facility)&&(!department||x.department_id===department));
 select.innerHTML='<option value="">Por atribuir</option>'+rows.map(x=>'<option value="'+esc(x.id)+'">'+esc(x.theatre_code)+' · '+esc(x.name)+'</option>').join('');
}
function renderSurgeryTheatreList(){
 const host=$('surgeryTheatreList');if(!host)return;const rows=surgeryWorkspaceData.theatres;
 host.innerHTML=rows.length?'<table><thead><tr><th>Código</th><th>Sala</th><th>Unidade</th><th>Estado</th></tr></thead><tbody>'+rows.map(x=>'<tr><td>'+esc(x.theatre_code)+'</td><td>'+esc(x.name)+'</td><td>'+esc((surgeryWorkspaceData.facilities.find(f=>f.id===x.facility_id)||{}).name||'—')+'</td><td>'+esc(({active:'Activa',inactive:'Inactiva',maintenance:'Manutenção'})[x.status]||x.status)+'</td></tr>').join('')+'</tbody></table>':'<div class="empty">Ainda não existem salas operatórias configuradas.</div>';
}
function surgeryStatusLabel(status){return ({requested:'Solicitado',scheduled:'Agendado',preop:'Preparação pré-operatória',in_progress:'Em execução',recovery:'Recobro',completed:'Concluído',cancelled:'Cancelado'})[status]||status;}
function renderSurgeryCases(){
 const host=$('surgeryCaseList');if(!host)return;const rows=surgeryWorkspaceData.cases;
 if(!rows.length){host.innerHTML='<div class="empty">Ainda não existem processos cirúrgicos nesta instituição.</div>';return;}
 const next={requested:['scheduled','Agendar'],scheduled:['preop','Iniciar preparação'],preop:['in_progress','Iniciar acto cirúrgico'],in_progress:['recovery','Enviar para recobro'],recovery:['completed','Concluir processo']};
 host.innerHTML=rows.map(c=>{
  const theatre=surgeryWorkspaceData.theatres.find(x=>x.id===c.theatre_id),surgeon=surgeryWorkspaceData.professionals.find(x=>x.id===c.surgeon_professional_id),anesthetist=surgeryWorkspaceData.professionals.find(x=>x.id===c.anesthetist_professional_id),n=next[c.status];
  const action=n?'<button type="button" class="btn btn-primary small" data-surgery-transition="'+esc(c.id)+'" data-next="'+n[0]+'">'+n[1]+'</button>':'';
  const cancel=['requested','scheduled','preop'].includes(c.status)?'<button type="button" class="btn btn-outline small" data-surgery-cancel="'+esc(c.id)+'">Cancelar</button>':'';
  const fields=[['consent_confirmed','Consentimento confirmado'],['patient_identity_confirmed','Identidade confirmada'],['surgical_site_marked','Local cirúrgico assinalado'],['allergy_reviewed','Alergias revistas'],['fasting_confirmed','Jejum confirmado'],['blood_products_required','Requer hemoderivados'],['blood_products_available','Hemoderivados disponíveis']];
  const theatreOptions=surgeryWorkspaceData.theatres.filter(t=>t.facility_id===c.facility_id&&t.department_id===c.department_id).map(t=>'<option value="'+esc(t.id)+'" '+(t.id===c.theatre_id?'selected':'')+'>'+esc(t.theatre_code)+' · '+esc(t.name)+'</option>').join('');
  const localDate=c.scheduled_at?new Date(c.scheduled_at).toLocaleString('sv-SE').replace(' ','T').slice(0,16):'';
  const checklist='<details style="margin-top:10px"><summary>Checklist de segurança, agendamento e notas</summary><div class="form-grid" style="margin-top:10px"><div class="field"><label>Sala operatória</label><select data-surgery-theatre><option value="">Por atribuir</option>'+theatreOptions+'</select></div><div class="field"><label>Data e hora previstas</label><input type="datetime-local" data-surgery-scheduled value="'+esc(localDate)+'"></div></div><div class="form-grid">'+fields.map(x=>'<label><input type="checkbox" data-surgery-check="'+x[0]+'" '+(c[x[0]]?'checked':'')+'> '+x[1]+'</label>').join('')+'</div><div class="field"><label>Notas pré-operatórias</label><textarea data-surgery-note="preoperative_notes" rows="2" maxlength="3000">'+esc(c.preoperative_notes||'')+'</textarea></div><div class="field"><label>Registo operatório</label><textarea data-surgery-note="operative_notes" rows="3" maxlength="5000">'+esc(c.operative_notes||'')+'</textarea></div><div class="field"><label>Plano pós-operatório</label><textarea data-surgery-note="postoperative_plan" rows="2" maxlength="3000">'+esc(c.postoperative_plan||'')+'</textarea></div><button type="button" class="btn btn-outline small" data-surgery-save="'+esc(c.id)+'">Guardar checklist e notas</button></details>';
  return '<article class="panel" data-surgery-row="'+esc(c.id)+'"><div class="panel-head"><div><b>'+esc(c.case_number)+' · '+esc(c.procedure_name)+'</b><div class="small muted">Paciente '+esc(c.patient_id.slice(0,8))+' · '+esc(c.urgency)+' · '+esc(theatre?.name||'Sala por atribuir')+'</div><div class="small muted">'+(c.scheduled_at?esc(new Date(c.scheduled_at).toLocaleString('pt-AO')):'Sem data/hora definida')+' · Cirurgião: '+esc(surgeon?.full_name||'Por atribuir')+' · Anestesista: '+esc(anesthetist?.full_name||'Por atribuir')+'</div></div><span class="status '+(['completed','cancelled'].includes(c.status)?'off':c.status==='in_progress'?'warn':'')+'">'+esc(surgeryStatusLabel(c.status))+'</span></div><p class="small">'+esc(c.clinical_indication)+'</p><div class="toolbar">'+action+cancel+'</div>'+checklist+'</article>';
 }).join('');
}
async function createSurgeryTheatre(e){
 e.preventDefault();const payload={organization_id:org(),facility_id:$('surgeryTheatreFacility').value,department_id:$('surgeryTheatreDepartment').value,theatre_code:$('surgeryTheatreCode').value.trim(),name:$('surgeryTheatreName').value.trim(),status:$('surgeryTheatreStatus').value,created_by:A.currentUser.id};
 if(!payload.facility_id||!payload.department_id)throw new Error('Seleccione a unidade e o departamento.');
 const r=await A.supabase.schema('hospital').from('operating_theatres').insert(payload);if(r.error)throw r.error;
 $('surgeryTheatreForm').reset();toast('Sala operatória registada.');await loadSurgeryWorkspace();
}
async function createSurgicalCase(e){
 e.preventDefault();const admission=surgeryWorkspaceData.admissions.find(x=>x.id===$('surgeryAdmission').value);if(!admission)throw new Error('Seleccione um internamento activo.');
 const facility=$('surgeryFacility').value,department=$('surgeryDepartment').value,theatreId=$('surgeryTheatre').value,scheduled=$('surgeryScheduledAt').value;
 if(!facility||!department)throw new Error('Seleccione a unidade e o departamento cirúrgico.');
 if(admission.facility_id!==facility)throw new Error('O internamento seleccionado pertence a outra unidade hospitalar.');
 const theatre=surgeryWorkspaceData.theatres.find(x=>x.id===theatreId);
 if(theatre&&(theatre.facility_id!==facility||theatre.department_id!==department))throw new Error('A sala seleccionada não pertence à unidade/departamento indicado.');
 const payload={organization_id:org(),facility_id:facility,department_id:department,patient_id:admission.patient_id,admission_id:admission.id,theatre_id:theatreId||null,case_number:'SO-'+new Date().toISOString().slice(0,10).replaceAll('-','')+'-'+Math.random().toString(36).slice(2,7).toUpperCase(),procedure_name:$('surgeryProcedure').value.trim(),clinical_indication:$('surgeryIndication').value.trim(),urgency:$('surgeryUrgency').value,status:'requested',scheduled_at:scheduled?new Date(scheduled).toISOString():null,estimated_duration_minutes:$('surgeryDuration').value?Number($('surgeryDuration').value):null,surgeon_professional_id:$('surgerySurgeon').value||null,anesthetist_professional_id:$('surgeryAnesthetist').value||null,anesthesia_type:$('surgeryAnesthesia').value,created_by:A.currentUser.id};
 const r=await A.supabase.schema('hospital').from('surgical_cases').insert(payload);if(r.error)throw r.error;
 $('surgeryCaseForm').reset();toast('Processo cirúrgico criado com registo de auditoria.');await loadSurgeryWorkspace();
}
async function transitionSurgeryCase(id,next){
 const row=surgeryWorkspaceData.cases.find(x=>x.id===id);if(!row)throw new Error('Processo cirúrgico não encontrado.');
 if(next==='scheduled'&&(!row.theatre_id||!row.scheduled_at))throw new Error('Para agendar, indique sala e data/hora. Edite os dados antes de agendar.');
 if(next==='in_progress'){
  const pending=[['consent_confirmed','Consentimento informado'],['patient_identity_confirmed','Confirmação da identidade do paciente'],['surgical_site_marked','Marcação do local cirúrgico'],['allergy_reviewed','Revisão de alergias'],['fasting_confirmed','Confirmação do jejum']].filter(([key])=>row[key]!==true).map(([,label])=>label);
  if(row.blood_products_required===true&&row.blood_products_available!==true)pending.push('Disponibilidade dos hemoderivados necessários');
  if(pending.length)throw new Error('Não é possível iniciar o acto cirúrgico. Checklist por concluir: '+pending.join('; ')+'.');
 }
 const r=await A.supabase.schema('hospital').from('surgical_cases').update({status:next}).eq('id',id).eq('organization_id',org()).select('id').single();if(r.error)throw r.error;
 toast('Estado actualizado: '+surgeryStatusLabel(next)+'.');await loadSurgeryWorkspace();
}
async function cancelSurgicalCase(id){
 const reason=prompt('Indique o motivo do cancelamento:');if(!reason||reason.trim().length<5)throw new Error('O motivo do cancelamento é obrigatório (mínimo 5 caracteres).');
 const r=await A.supabase.schema('hospital').from('surgical_cases').update({status:'cancelled',cancellation_reason:reason.trim()}).eq('id',id).eq('organization_id',org()).select('id').single();if(r.error)throw r.error;
 toast('Processo cirúrgico cancelado e auditado.');await loadSurgeryWorkspace();
}
async function saveSurgeryChecklist(id){
 const row=document.querySelector('[data-surgery-row="'+id+'"]');if(!row)throw new Error('Processo cirúrgico não encontrado.');
 const payload={};row.querySelectorAll('[data-surgery-check]').forEach(x=>payload[x.dataset.surgeryCheck]=x.checked);row.querySelectorAll('[data-surgery-note]').forEach(x=>payload[x.dataset.surgeryNote]=x.value.trim()||null);const theatre=row.querySelector('[data-surgery-theatre]'),scheduled=row.querySelector('[data-surgery-scheduled]');if(theatre)payload.theatre_id=theatre.value||null;if(scheduled)payload.scheduled_at=scheduled.value?new Date(scheduled.value).toISOString():null;
 const r=await A.supabase.schema('hospital').from('surgical_cases').update(payload).eq('id',id).eq('organization_id',org()).select('id').single();if(r.error)throw r.error;
 toast('Checklist e notas guardados.');await loadSurgeryWorkspace();
}


function bindSurgeryPage(){
 if($('surgeryRefresh'))$('surgeryRefresh').addEventListener('click',()=>loadSurgeryWorkspace().catch(err=>toast(err.message||'Falha ao actualizar bloco operatório','error')));
 if($('surgeryTheatreForm'))$('surgeryTheatreForm').addEventListener('submit',e=>createSurgeryTheatre(e).catch(err=>toast(err.message||'Falha ao registar sala','error')));
 if($('surgeryCaseForm'))$('surgeryCaseForm').addEventListener('submit',e=>createSurgicalCase(e).catch(err=>toast(err.message||'Falha ao criar processo cirúrgico','error')));
 if($('surgeryFacility'))$('surgeryFacility').addEventListener('change',renderSurgeryTheatreOptions);
 if($('surgeryDepartment'))$('surgeryDepartment').addEventListener('change',renderSurgeryTheatreOptions);
 if($('surgeryCaseList'))$('surgeryCaseList').addEventListener('click',e=>{
  const t=e.target.closest('[data-surgery-transition]'),c=e.target.closest('[data-surgery-cancel]'),b=e.target.closest('[data-surgery-save]');
  if(t){t.disabled=true;transitionSurgeryCase(t.dataset.surgeryTransition,t.dataset.next).catch(err=>{t.disabled=false;toast(err.message||'Falha na transição','error')});}
  else if(c){c.disabled=true;cancelSurgicalCase(c.dataset.surgeryCancel).catch(err=>{c.disabled=false;toast(err.message||'Falha no cancelamento','error')});}
  else if(b){b.disabled=true;saveSurgeryChecklist(b.dataset.surgerySave).catch(err=>{b.disabled=false;toast(err.message||'Falha ao guardar checklist','error')});}
 });
}
window.NOVA_SurgeryModule={render:renderSurgeryWorkspace,load:loadSurgeryWorkspace,bind:bindSurgeryPage};
})();
