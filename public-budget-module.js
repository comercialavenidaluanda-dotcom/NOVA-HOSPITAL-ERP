/* NOVA HOSPITAL ERP — Execução orçamental pública. Sem dados demonstrativos. */
(()=> {
'use strict';
const A=window.NOVA_ERP_API;
if(!A)throw new Error('Ponte NOVA ERP indisponível.');
const $=A.$,esc=A.esc,toast=A.toast,org=()=>A.org();
let state={data:null,busy:false};
const fmt=v=>new Intl.NumberFormat('pt-AO',{style:'currency',currency:'AOA',maximumFractionDigits:2}).format(Number(v)||0);
const arr=v=>Array.isArray(v)?v:[];
function render(){
 const title='Orçamento, Cabimentação e Execução Pública';
 return A.pageHead(title,'Execução orçamental institucional · dados reais do Supabase · moeda AOA')+
 '<div class="panel"><div class="panel-head"><div><h2>Execução orçamental</h2><p class="small muted">Saldos, cabimentações, despesas e ordens de pagamento. A aprovação respeita a separação de funções.</p></div><button class="btn btn-outline" id="pbRefresh" type="button">Actualizar</button></div><div id="pbStatus" class="notice">A consultar dados reais da instituição…</div><div id="pbKpis" class="grid"></div></div>'+
 '<section class="panel"><h2>Programas e dotações</h2><div id="pbPrograms" class="table-wrap"><div class="empty">A carregar programas…</div></div></section>'+
 '<section class="panel"><h2>Rubricas e saldos disponíveis</h2><div id="pbAppropriations" class="table-wrap"><div class="empty">A carregar rubricas…</div></div></section>'+
 '<section class="panel"><div class="panel-head"><div><h2>Nova cabimentação</h2><p class="small muted">O registo começa em rascunho. A reserva de saldo só ocorre após aprovação por utilizador autorizado diferente do autor.</p></div></div>'+
 '<form id="pbCommitmentForm"><div class="form-grid"><div class="field"><label>Rubrica orçamental *</label><select id="pbAppropriation" required><option value="">Seleccione uma rubrica aprovada</option></select></div><div class="field"><label>Tipo de compromisso *</label><select id="pbCommitmentType"><option value="cabimentacao">Cabimentação</option><option value="contract">Contrato</option><option value="purchase_order">Ordem de compra</option><option value="payroll">Folha salarial</option><option value="other">Outro</option></select></div><div class="field"><label>Valor (AOA) *</label><input id="pbAmount" type="number" min="0.01" step="0.01" required></div><div class="field"><label>Beneficiário</label><input id="pbBeneficiary" maxlength="200"></div><div class="field"><label>NIF do beneficiário</label><input id="pbTaxId" maxlength="40"></div><div class="field"><label>Referência de contratação / compra</label><input id="pbProcurementRef" maxlength="120"></div><div class="field wide"><label>Descrição e fundamento *</label><textarea id="pbDescription" required maxlength="3000" rows="3"></textarea></div></div><button class="btn btn-primary" type="submit">Guardar cabimentação em rascunho</button></form></section>'+
 '<section class="panel"><h2>Compromissos e cabimentações</h2><div id="pbCommitments" class="table-wrap"><div class="empty">A carregar compromissos…</div></div></section>'+
 '<section class="panel"><h2>Despesas, liquidações e pagamentos</h2><div id="pbExpenditures" class="table-wrap"><div class="empty">A carregar despesas…</div></div><div id="pbPayments" class="table-wrap"></div></section>'+
 '<section class="panel"><h2>Histórico de operações</h2><div id="pbEvents" class="table-wrap"><div class="empty">A carregar histórico…</div></div></section>';
}
function table(host,heads,rows,empty){
 const el=$(host);if(!el)return;
 el.innerHTML=rows.length?'<table><thead><tr>'+heads.map(h=>'<th>'+h+'</th>').join('')+'</tr></thead><tbody>'+rows.join('')+'</tbody></table>':'<div class="empty">'+empty+'</div>';
}
function renderData(d){
 state.data=d||{};const t=d.totals||{},p=d.permissions||{};
 $('pbKpis').innerHTML=[
 ['Programas',t.programs||0],['Rubricas',t.appropriations||0],['Dotação revista',fmt(t.revised_amount)],['Saldo por cabimentar',fmt(t.available_to_reserve)],['Cabimentado',fmt(t.committed_amount)],['Liquidado',fmt(t.liquidated_amount)],['Pago',fmt(t.paid_amount)],['Ajustes pendentes',t.pending_adjustments_count||0]
 ].map(x=>A.stat(x[0],String(x[1]),'Dados institucionais')).join('');
 $('pbStatus').className='notice';
 $('pbStatus').textContent='Dados actualizados. '+(p.can_manage?'Gestão autorizada. ':'Consulta apenas. ')+(p.can_approve?'Aprovação orçamental autorizada. ':'Aprovação não atribuída a esta conta.');
 const form=$('pbCommitmentForm');if(form)form.querySelectorAll('input,select,textarea,button').forEach(el=>{el.disabled=!p.can_manage;});
 const programs=arr(d.programs),apps=arr(d.appropriations);
 table('pbPrograms',['Ano','Código','Programa','Classificação funcional','Centro de custo','Estado'],programs.map(x=>'<tr><td>'+esc(x.fiscal_year)+'</td><td>'+esc(x.program_code)+'</td><td>'+esc(x.program_name)+'</td><td>'+esc(x.functional_classification||'—')+'</td><td>'+esc(x.cost_center_code||'—')+'</td><td>'+esc(x.status)+'</td></tr>'),'Não existem programas registados.');
 table('pbAppropriations',['Rubrica','Descrição','Programa','Dotação revista','Reservado','Comprometido','Liquidado','Pago','Saldo disponível','Estado'],apps.map(x=>'<tr><td>'+esc(x.appropriation_code)+'</td><td>'+esc(x.description)+'</td><td>'+esc(x.program_name||x.program_code||'—')+'</td><td>'+fmt(x.initial_amount+x.revised_amount)+'</td><td>'+fmt(x.reserved_amount)+'</td><td>'+fmt(x.committed_amount)+'</td><td>'+fmt(x.liquidated_amount)+'</td><td>'+fmt(x.paid_amount)+'</td><td>'+fmt(x.available_after_commitments??x.available_to_reserve)+'</td><td>'+esc(x.status)+'</td></tr>'),'Não existem dotações registadas.');
 $('pbAppropriation').innerHTML='<option value="">Seleccione uma rubrica aprovada</option>'+apps.filter(x=>['approved','active'].includes(x.status)).map(x=>'<option value="'+esc(x.appropriation_id||x.id)+'">'+esc(x.appropriation_code)+' · '+esc(x.description)+' · '+fmt(x.available_after_commitments??x.available_to_reserve)+'</option>').join('');
 const commits=arr(d.commitments);
 table('pbCommitments',['Número','Data','Tipo','Beneficiário','Descrição','Valor','Estado','Acção'],commits.map(x=>'<tr><td>'+esc(x.commitment_number)+'</td><td>'+esc(x.commitment_date)+'</td><td>'+esc(x.commitment_type)+'</td><td>'+esc(x.beneficiary_name||'—')+'</td><td>'+esc(x.description)+'</td><td>'+fmt(x.amount)+'</td><td>'+esc(x.status)+'</td><td>'+((x.status==='draft'&&p.can_manage)?'<button class="btn btn-outline small" data-pb-action="submit" data-id="'+esc(x.id)+'">Submeter</button>':'')+((x.status==='submitted'&&p.can_approve&&x.created_by!==A.currentUser?.id)?'<button class="btn btn-primary small" data-pb-action="approve" data-id="'+esc(x.id)+'">Aprovar</button>':'')+'</td></tr>'),'Não existem compromissos registados.');
 const exps=arr(d.expenditures);
 table('pbExpenditures',['Número','Data','Tipo','Descrição','Documento','Valor','Estado'],exps.map(x=>'<tr><td>'+esc(x.expenditure_number)+'</td><td>'+esc(x.expenditure_date)+'</td><td>'+esc(x.expenditure_type)+'</td><td>'+esc(x.description)+'</td><td>'+esc(x.document_reference||'—')+'</td><td>'+fmt(x.gross_amount)+'</td><td>'+esc(x.status)+'</td></tr>'),'Não existem despesas registadas.');
 const pays=arr(d.payment_orders);
 table('pbPayments',['Ordem','Beneficiário','Método','Valor','Vencimento','Referência','Estado'],pays.map(x=>'<tr><td>'+esc(x.payment_order_number)+'</td><td>'+esc(x.beneficiary_name)+'</td><td>'+esc(x.payment_method)+'</td><td>'+fmt(x.amount)+'</td><td>'+esc(x.due_date||'—')+'</td><td>'+esc(x.payment_reference||'—')+'</td><td>'+esc(x.status)+'</td></tr>'),'Não existem ordens de pagamento registadas.');
 const events=arr(d.workflow_events);
 table('pbEvents',['Data/hora','Recurso','Operação','Estado anterior','Estado novo','Motivo'],events.map(x=>'<tr><td>'+esc(new Date(x.occurred_at).toLocaleString('pt-PT'))+'</td><td>'+esc(x.resource_type)+'</td><td>'+esc(x.event_action)+'</td><td>'+esc(x.from_status||'—')+'</td><td>'+esc(x.to_status||'—')+'</td><td>'+esc(x.reason||'—')+'</td></tr>'),'Não existem operações registadas.');
}
async function load(){
 if(!$('pbStatus'))return;
 $('pbStatus').textContent='A consultar execução orçamental…';
 const {data,error}=await A.supabase.rpc('api_budget_execution_workspace',{p_organization_id:org()});
 if(error)throw error;
 renderData(data);
}
async function commitmentAction(action,id){
 const {error}=await A.supabase.rpc('api_budget_commitment_workflow',{p_action:action,p_organization_id:org(),p_commitment_id:id});
 if(error)throw error;
 toast(action==='approve'?'Cabimentação aprovada e saldo reservado.':'Cabimentação submetida para aprovação.');
 await load();
}
async function saveCommitment(e){
 e.preventDefault();const btn=e.submitter;if(btn)btn.disabled=true;
 try{
 const args={p_action:'create_draft',p_organization_id:org(),p_appropriation_id:$('pbAppropriation').value,p_commitment_type:$('pbCommitmentType').value,p_amount:Number($('pbAmount').value),p_beneficiary_name:$('pbBeneficiary').value.trim()||null,p_beneficiary_tax_id:$('pbTaxId').value.trim()||null,p_procurement_reference:$('pbProcurementRef').value.trim()||null,p_description:$('pbDescription').value.trim()};
 const {error}=await A.supabase.rpc('api_budget_commitment_workflow',args);if(error)throw error;
 $('pbCommitmentForm').reset();toast('Cabimentação guardada em rascunho.');await load();
 }finally{if(btn)btn.disabled=false;}
}
function bind(){
 const refresh=$('pbRefresh');if(refresh&&refresh.dataset.bound!=='1'){refresh.dataset.bound='1';refresh.addEventListener('click',()=>load().catch(e=>toast(e.message||'Falha ao actualizar orçamento','error')));}
 const form=$('pbCommitmentForm');if(form&&form.dataset.bound!=='1'){form.dataset.bound='1';form.addEventListener('submit',e=>saveCommitment(e).catch(x=>toast(x.message||'Falha ao guardar cabimentação','error')));}
 document.querySelectorAll('[data-pb-action]').forEach(b=>{if(b.dataset.bound==='1')return;b.dataset.bound='1';b.addEventListener('click',()=>commitmentAction(b.dataset.pbAction,b.dataset.id).catch(e=>toast(e.message||'Operação orçamental recusada','error')));});
}
window.NOVA_PublicBudgetModule={render,load,bind};
})();