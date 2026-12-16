(()=>{
'use strict';
const A=window.NOVA_ERP_API;if(!A)throw new Error('NOVA ERP bridge indisponível.');
const $=A.$,esc=A.esc,toast=A.toast,org=()=>A.org(),hospital=()=>A.supabase.schema('hospital'),pharmacy=()=>A.supabase.schema('pharmacy');
let state={facilities:[],departments:[],suppliers:[],requisitions:[],items:[],tab:'requests'};
const val=id=>($(id)?.value||'').trim();
const fmt=v=>new Intl.NumberFormat('pt-AO',{maximumFractionDigits:2}).format(Number(v)||0);
const date=v=>v?new Date(v).toLocaleDateString('pt-AO'):'—';
const label=v=>String(v||'').replaceAll('_',' ');
function render(){
return A.pageHead('Aprovisionamento e Compras','Requisições internas, fornecedores, propostas, encomendas e recepção de materiais e serviços.')+
'<div class="grid" id="procKpis">'+A.stat('Requisições','—','Submetidas')+A.stat('Em análise','—','Aprovação')+A.stat('Encomendas','—','Em curso')+A.stat('Fornecedores','—','Cadastro partilhado')+'</div>'+
'<div class="panel"><div class="toolbar"><button class="btn btn-primary" id="procTabRequests" type="button">Requisições de compra</button><button class="btn btn-outline" id="procTabSuppliers" type="button">Fornecedores</button><button class="btn btn-outline" id="procRefresh" type="button">Actualizar</button></div></div>'+
'<section id="procRequestsPanel"><div class="panel"><h2>Nova requisição interna</h2><p class="small muted">A requisição é submetida com uma primeira linha de material ou serviço. Linhas adicionais, cotações e aprovação seguem o mesmo processo de aquisição.</p>'+
'<form id="procRequestForm"><div class="form-grid">'+
'<div class="field"><label>Unidade *</label><select id="prFacility" required></select></div><div class="field"><label>Departamento *</label><select id="prDepartment" required></select></div>'+
'<div class="field"><label>Tipo *</label><select id="prType"><option value="goods">Material / bem</option><option value="service">Serviço</option><option value="asset">Activo patrimonial</option><option value="maintenance">Manutenção</option><option value="other">Outro</option></select></div>'+
'<div class="field"><label>Prioridade</label><select id="prPriority"><option value="normal">Normal</option><option value="low">Baixa</option><option value="high">Alta</option><option value="critical">Crítica</option></select></div>'+
'<div class="field wide"><label>Assunto *</label><input id="prTitle" required minlength="3" maxlength="180"></div>'+
'<div class="field wide"><label>Justificação da necessidade *</label><textarea id="prJustification" required minlength="5" maxlength="4000" rows="3"></textarea></div>'+
'<div class="field"><label>Data necessária</label><input id="prNeededBy" type="date"></div><div class="field"><label>Centro de custo</label><input id="prCostCenter" maxlength="80"></div>'+
'<div class="field"><label>Moeda</label><select id="prCurrency"><option value="AOA">AOA — Kwanza</option><option value="USD">USD — Dólar</option><option value="EUR">EUR — Euro</option></select></div>'+
'<div class="field"><label>Categoria do artigo</label><select id="prCategory"><option value="general">Geral</option><option value="medical_supplies">Material médico</option><option value="consumables">Consumíveis</option><option value="equipment">Equipamento</option><option value="it">Informática</option><option value="maintenance">Manutenção</option><option value="services">Serviços</option></select></div>'+
'<div class="field wide"><label>Descrição do material / serviço *</label><input id="prItem" required minlength="2" maxlength="240"></div>'+
'<div class="field"><label>Quantidade *</label><input id="prQty" type="number" min="0.001" step="0.001" value="1" required></div><div class="field"><label>Unidade de medida</label><input id="prUnit" value="un" maxlength="24"></div>'+
'<div class="field"><label>Custo unitário estimado</label><input id="prUnitCost" type="number" min="0" step="0.01" value="0"></div><div class="field"><label>Especificação técnica</label><input id="prSpec" maxlength="500"></div>'+
'<div class="field wide"><label>Observações</label><textarea id="prNotes" rows="2" maxlength="2000"></textarea></div>'+
'</div><div class="toolbar"><button class="btn btn-primary" type="submit">Submeter requisição</button></div></form></div>'+
'<div class="panel"><div class="panel-head"><div><h2>Requisições submetidas</h2><p class="small muted">Acompanhamento do circuito de aquisição.</p></div></div><div id="procRequisitionList"><div class="empty">A carregar requisições…</div></div></div></section>'+
'<section id="procSuppliersPanel" class="hidden"><div class="panel"><h2>Novo fornecedor</h2><p class="small muted">Cadastro partilhado com a farmácia: o mesmo fornecedor não precisa de ser registado duas vezes.</p><form id="procSupplierForm"><div class="form-grid">'+
'<div class="field"><label>Código *</label><input id="psCode" required maxlength="40"></div><div class="field"><label>Nome / denominação legal *</label><input id="psName" required maxlength="180"></div>'+
'<div class="field"><label>NIF</label><input id="psTax" maxlength="40"></div><div class="field"><label>Contacto</label><input id="psContact" maxlength="120"></div>'+
'<div class="field"><label>Telefone</label><input id="psPhone" maxlength="40"></div><div class="field"><label>Email</label><input id="psEmail" type="email" maxlength="180"></div>'+
'<div class="field wide"><label>Observações</label><textarea id="psNotes" rows="2" maxlength="1500"></textarea></div></div><button class="btn btn-primary" type="submit">Guardar fornecedor</button></form></div>'+
'<div class="panel"><h2>Cadastro de fornecedores</h2><div id="procSupplierList"><div class="empty">A carregar fornecedores…</div></div></div></section>';
}
function fillOptions(){
$('prFacility').innerHTML='<option value="">Seleccione a unidade</option>'+state.facilities.map(x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>').join('');
const fill=()=>{const f=val('prFacility');$('prDepartment').innerHTML='<option value="">Seleccione o departamento</option>'+state.departments.filter(x=>!f||x.facility_id===f).map(x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>').join('');};
if($('prFacility').dataset.bound!=='1'){$('prFacility').dataset.bound='1';$('prFacility').addEventListener('change',fill);}fill();
}
function renderLists(){
const r=$('procRequisitionList');if(r)r.innerHTML=state.requisitions.length?'<div class="table-wrap"><table><thead><tr><th>Referência</th><th>Pedido</th><th>Tipo</th><th>Prioridade</th><th>Estado</th><th>Estimativa</th><th></th></tr></thead><tbody>'+state.requisitions.map(x=>'<tr><td><b>'+esc(x.request_code)+'</b><br><small>'+esc(date(x.created_at))+'</small></td><td>'+esc(x.title)+'</td><td>'+esc(label(x.request_type))+'</td><td>'+esc(label(x.priority))+'</td><td>'+esc(label(x.status))+'</td><td>'+fmt(x.estimated_total)+' '+esc(x.currency_code)+'</td><td><button class="btn btn-outline btn-sm" data-proc-doc="'+esc(x.id)+'">Emitir pedido PDF</button></td></tr>').join('')+'</tbody></table></div>':'<div class="empty">Ainda não existem requisições visíveis para esta conta.</div>';
const s=$('procSupplierList');if(s)s.innerHTML=state.suppliers.length?'<div class="table-wrap"><table><thead><tr><th>Código</th><th>Fornecedor</th><th>NIF</th><th>Contacto</th><th>Telefone</th><th>Estado</th></tr></thead><tbody>'+state.suppliers.map(x=>'<tr><td><b>'+esc(x.supplier_code)+'</b></td><td>'+esc(x.legal_name)+'</td><td>'+esc(x.tax_id||'—')+'</td><td>'+esc(x.contact_name||x.email||'—')+'</td><td>'+esc(x.phone||'—')+'</td><td>'+esc(label(x.status))+'</td></tr>').join('')+'</tbody></table></div>':'<div class="empty">Não existem fornecedores visíveis para esta conta.</div>';
const k=$('procKpis');if(k)k.innerHTML=A.stat('Requisições',state.requisitions.length,'Submetidas')+A.stat('Em análise',state.requisitions.filter(x=>['submitted','under_review'].includes(x.status)).length,'Aprovação')+A.stat('Encomendas','—','Fase seguinte')+A.stat('Fornecedores',state.suppliers.length,'Cadastro partilhado');
r?.querySelectorAll('[data-proc-doc]').forEach(b=>b.addEventListener('click',()=>issueRequestDocument(b.dataset.procDoc)));
}
async function load(){
bind();
const [f,d,r,s]=await Promise.all([
A.supabase.schema('core').from('facilities').select('id,name').eq('organization_id',org()).order('name'),
A.supabase.schema('core').from('departments').select('id,name,facility_id').eq('organization_id',org()).order('name'),
hospital().from('procurement_requisitions').select('*').eq('organization_id',org()).order('created_at',{ascending:false}).limit(200),
pharmacy().from('suppliers').select('id,supplier_code,legal_name,tax_id,contact_name,phone,email,status').eq('organization_id',org()).order('legal_name').limit(500)
]);
if(f.error)throw f.error;if(d.error)throw d.error;
state.facilities=f.data||[];state.departments=d.data||[];
state.requisitions=r.error?[]:(r.data||[]);state.suppliers=s.error?[]:(s.data||[]);
fillOptions();renderLists();
if(r.error)toast('Sem acesso à lista de requisições: '+r.error.message,'error');
if(s.error)toast('Sem acesso ao cadastro de fornecedores: '+s.error.message,'error');
}
async function submitRequest(e){
e.preventDefault();const b=e.submitter;if(b)b.disabled=true;
try{
const args={p_organization_id:org(),p_facility_id:val('prFacility'),p_department_id:val('prDepartment'),p_request_type:val('prType'),p_title:val('prTitle'),p_justification:val('prJustification'),p_priority:val('prPriority'),p_needed_by:val('prNeededBy')||null,p_currency_code:val('prCurrency'),p_item_description:val('prItem'),p_item_category:val('prCategory'),p_specification:val('prSpec')||null,p_quantity:Number(val('prQty')),p_unit_of_measure:val('prUnit')||'un',p_estimated_unit_cost:Number(val('prUnitCost')||0),p_cost_center:val('prCostCenter')||null,p_notes:val('prNotes')||null};
const {data,error}=await A.supabase.rpc('api_create_procurement_requisition',args);if(error)throw error;
e.target.reset();fillOptions();toast('Requisição '+data.request_code+' submetida com sucesso.');await load();
}catch(err){toast(err.message||'Não foi possível submeter a requisição.','error');}finally{if(b)b.disabled=false;}
}
async function submitSupplier(e){
e.preventDefault();const b=e.submitter;if(b)b.disabled=true;
try{
const payload={organization_id:org(),supplier_code:val('psCode'),legal_name:val('psName'),tax_id:val('psTax')||null,contact_name:val('psContact')||null,phone:val('psPhone')||null,email:val('psEmail')||null,notes:val('psNotes')||null,address:{},created_by:A.currentUser.id};
const {error}=await pharmacy().from('suppliers').insert(payload);if(error)throw error;
e.target.reset();toast('Fornecedor registado no cadastro partilhado.');await load();
}catch(err){toast(err.message||'Não foi possível guardar o fornecedor.','error');}finally{if(b)b.disabled=false;}
}
async function issueRequestDocument(id){
const x=state.requisitions.find(r=>r.id===id);if(!x)return;
try{
const {data:items,error}=await hospital().from('procurement_requisition_items').select('*').eq('organization_id',org()).eq('requisition_id',id);if(error)throw error;
const {data:facility}=await A.supabase.schema('core').from('facilities').select('name').eq('id',x.facility_id).single();
const {data:department}=await A.supabase.schema('core').from('departments').select('name').eq('id',x.department_id).single();
const content={document_title:'Pedido de compra',request_code:x.request_code,request_type:label(x.request_type),title:x.title,justification:x.justification,priority:label(x.priority),status:label(x.status),facility:facility?.name||'—',department:department?.name||'—',needed_by:x.needed_by||'—',estimated_total:x.estimated_total,currency:x.currency_code,items:(items||[]).map(i=>({description:i.item_description,quantity:i.quantity,unit:i.unit_of_measure,estimated_unit_cost:i.estimated_unit_cost,line_total:i.estimated_line_total}))};
const result=await A.issueDocument({p_organization_id:org(),p_document_code:'PURCHASE_REQUEST',p_patient_id:null,p_related_resource_type:'procurement_requisition',p_related_resource_id:id,p_content:content});
await A.printIssuedDocument(result);toast('Pedido emitido e arquivado no centro documental.');
}catch(err){toast(err.message||'Falha na emissão do pedido. Verifique as permissões documentais.','error');}
}
function bind(){
const once=(id,event,fn)=>{const el=$(id);if(el&&el.dataset.procBound!=='1'){el.dataset.procBound='1';el.addEventListener(event,fn);}};
once('procRequestForm','submit',submitRequest);once('procSupplierForm','submit',submitSupplier);once('procRefresh','click',()=>load().catch(e=>toast(e.message,'error')));
once('procTabRequests','click',()=>{$('procRequestsPanel').classList.remove('hidden');$('procSuppliersPanel').classList.add('hidden');});
once('procTabSuppliers','click',()=>{$('procSuppliersPanel').classList.remove('hidden');$('procRequestsPanel').classList.add('hidden');});
}
window.NOVA_ProcurementModule={render,load,bind};
})();