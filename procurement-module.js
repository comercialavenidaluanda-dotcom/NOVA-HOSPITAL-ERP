(()=>{
'use strict';
const A=window.NOVA_ERP_API;if(!A)throw new Error('NOVA ERP bridge indisponível.');
const $=A.$,esc=A.esc,toast=A.toast,org=()=>A.org(),hospital=()=>A.supabase.schema('hospital'),pharmacy=()=>A.supabase.schema('pharmacy');
let state={facilities:[],departments:[],suppliers:[],requisitions:[],quotes:[],orders:[],orderItems:[],items:[],tab:'requests'};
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
'<div class="field wide"><label>Linhas de material / serviço *</label><div id="procReqLines"></div><button class="btn btn-outline btn-sm" id="procAddLine" type="button">+ Adicionar artigo / serviço</button></div>'+
'<div class="field wide"><label>Observações</label><textarea id="prNotes" rows="2" maxlength="2000"></textarea></div>'+
'</div><div class="toolbar"><button class="btn btn-primary" type="submit">Submeter requisição</button></div></form></div>'+
'<div class="panel"><div class="panel-head"><div><h2>Requisições submetidas</h2><p class="small muted">Acompanhamento do circuito de aquisição.</p></div></div><div id="procRequisitionList"><div class="empty">A carregar requisições…</div></div></div></section>'+
'<section id="procSuppliersPanel" class="hidden"><div class="panel"><h2>Novo fornecedor</h2><p class="small muted">Cadastro partilhado com a farmácia: o mesmo fornecedor não precisa de ser registado duas vezes.</p><form id="procSupplierForm"><div class="form-grid">'+
'<div class="field"><label>Código *</label><input id="psCode" required maxlength="40"></div><div class="field"><label>Nome / denominação legal *</label><input id="psName" required maxlength="180"></div>'+
'<div class="field"><label>NIF</label><input id="psTax" maxlength="40"></div><div class="field"><label>Contacto</label><input id="psContact" maxlength="120"></div>'+
'<div class="field"><label>Telefone</label><input id="psPhone" maxlength="40"></div><div class="field"><label>Email</label><input id="psEmail" type="email" maxlength="180"></div>'+
'<div class="field wide"><label>Observações</label><textarea id="psNotes" rows="2" maxlength="1500"></textarea></div></div><button class="btn btn-primary" type="submit">Guardar fornecedor</button></form></div>'+
'<div class="panel"><h2>Cadastro de fornecedores</h2><div id="procSupplierList"><div class="empty">A carregar fornecedores…</div></div></div></section><div class="panel"><h2>Cotações e encomendas</h2><div class="grid"><div><h3>Cotações recebidas</h3><div id="procQuoteList"><div class="empty">A carregar…</div></div></div><div><h3>Encomendas</h3><div id="procOrderList"><div class="empty">A carregar…</div></div></div></div></div>';
}

const itemCategories=[['general','Geral'],['medical_supplies','Material médico'],['consumables','Consumíveis'],['equipment','Equipamento'],['it','Informática'],['maintenance','Manutenção'],['services','Serviços']];
function addRequestLine(){
const host=$('procReqLines');if(!host)return;
const index=host.querySelectorAll('.proc-req-line').length;
const row=document.createElement('div');row.className='proc-req-line panel';row.style.marginTop='10px';
row.innerHTML='<div class="form-grid">'+
'<div class="field wide"><label>Descrição *</label><input data-field="item_description" required minlength="2" maxlength="240"></div>'+
'<div class="field"><label>Categoria</label><select data-field="item_category">'+itemCategories.map(x=>'<option value="'+x[0]+'">'+x[1]+'</option>').join('')+'</select></div>'+
'<div class="field"><label>Quantidade *</label><input data-field="quantity" type="number" min="0.001" step="0.001" value="1" required></div>'+
'<div class="field"><label>Unidade</label><input data-field="unit_of_measure" value="un" maxlength="24"></div>'+
'<div class="field"><label>Custo unitário estimado</label><input data-field="estimated_unit_cost" type="number" min="0" step="0.01" value="0" required></div>'+
'<div class="field wide"><label>Especificação técnica</label><input data-field="specification" maxlength="500"></div>'+
'</div><div class="toolbar"><span class="small muted">Linha '+(index+1)+'</span><button class="btn btn-outline btn-sm" type="button" data-remove-line>Remover linha</button></div>';
row.querySelector('[data-remove-line]').addEventListener('click',()=>{if(host.querySelectorAll('.proc-req-line').length<=1){toast('A requisição deve manter pelo menos uma linha.','error');return;}row.remove();renumberRequestLines();});
host.appendChild(row);renumberRequestLines();
}
function renumberRequestLines(){const host=$('procReqLines');if(!host)return;host.querySelectorAll('.proc-req-line').forEach((row,i)=>{const tag=row.querySelector('.toolbar .small');if(tag)tag.textContent='Linha '+(i+1);});}
function collectRequestLines(){
const host=$('procReqLines');const rows=[...(host?.querySelectorAll('.proc-req-line')||[])];
return rows.map(row=>{const get=k=>row.querySelector('[data-field="'+k+'"]')?.value?.trim()||'';return {item_description:get('item_description'),item_category:get('item_category'),quantity:Number(get('quantity')),unit_of_measure:get('unit_of_measure')||'un',estimated_unit_cost:Number(get('estimated_unit_cost')),specification:get('specification')||null};});
}

function fillOptions(){
$('prFacility').innerHTML='<option value="">Seleccione a unidade</option>'+state.facilities.map(x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>').join('');
const fill=()=>{const f=val('prFacility');$('prDepartment').innerHTML='<option value="">Seleccione o departamento</option>'+state.departments.filter(x=>!f||x.facility_id===f).map(x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>').join('');};
if($('prFacility').dataset.bound!=='1'){$('prFacility').dataset.bound='1';$('prFacility').addEventListener('change',fill);}fill();
}
function renderLists(){
const r=$('procRequisitionList');if(r)r.innerHTML=state.requisitions.length?'<div class="table-wrap"><table><thead><tr><th>Referência</th><th>Pedido</th><th>Tipo</th><th>Prioridade</th><th>Estado</th><th>Estimativa</th><th></th></tr></thead><tbody>'+state.requisitions.map(x=>'<tr><td><b>'+esc(x.request_code)+'</b><br><small>'+esc(date(x.created_at))+'</small></td><td>'+esc(x.title)+'</td><td>'+esc(label(x.request_type))+'</td><td>'+esc(label(x.priority))+'</td><td>'+esc(label(x.status))+'</td><td>'+fmt(x.estimated_total)+' '+esc(x.currency_code)+'</td><td><button class="btn btn-outline btn-sm" data-proc-doc="'+esc(x.id)+'">PDF</button> <button class="btn btn-outline btn-sm" data-proc-review="'+esc(x.id)+'">Aprovar</button> <button class="btn btn-outline btn-sm" data-proc-quote="'+esc(x.id)+'">Registar cotação</button></td></tr>').join('')+'</tbody></table></div>':'<div class="empty">Ainda não existem requisições visíveis para esta conta.</div>';
const s=$('procSupplierList');if(s)s.innerHTML=state.suppliers.length?'<div class="table-wrap"><table><thead><tr><th>Código</th><th>Fornecedor</th><th>NIF</th><th>Contacto</th><th>Telefone</th><th>Estado</th></tr></thead><tbody>'+state.suppliers.map(x=>'<tr><td><b>'+esc(x.supplier_code)+'</b></td><td>'+esc(x.legal_name)+'</td><td>'+esc(x.tax_id||'—')+'</td><td>'+esc(x.contact_name||x.email||'—')+'</td><td>'+esc(x.phone||'—')+'</td><td>'+esc(label(x.status))+'</td></tr>').join('')+'</tbody></table></div>':'<div class="empty">Não existem fornecedores visíveis para esta conta.</div>';
const k=$('procKpis');if(k)k.innerHTML=A.stat('Requisições',state.requisitions.length,'Submetidas')+A.stat('Em análise',state.requisitions.filter(x=>['submitted','under_review'].includes(x.status)).length,'Aprovação')+A.stat('Encomendas',state.orders.length,'Emissão e recepção')+A.stat('Fornecedores',state.suppliers.length,'Cadastro partilhado');
r?.querySelectorAll('[data-proc-doc]').forEach(b=>b.addEventListener('click',()=>issueRequestDocument(b.dataset.procDoc)));
r?.querySelectorAll('[data-proc-review]').forEach(b=>b.addEventListener('click',()=>reviewRequisition(b.dataset.procReview)));
r?.querySelectorAll('[data-proc-quote]').forEach(b=>b.addEventListener('click',()=>registerQuote(b.dataset.procQuote)));
const q=$('procQuoteList');if(q)q.innerHTML=state.quotes.length?'<div class="table-wrap"><table><thead><tr><th>Fornecedor</th><th>Referência</th><th>Total</th><th>Estado</th><th></th></tr></thead><tbody>'+state.quotes.map(x=>'<tr><td>'+esc(x.supplier_name||'Fornecedor')+'</td><td>'+esc(x.quote_number||x.id.slice(0,8))+'</td><td>'+fmt(x.total_amount)+' '+esc(x.currency_code)+'</td><td>'+esc(label(x.status))+'</td><td><button class="btn btn-outline btn-sm" data-proc-quote-doc="'+esc(x.id)+'">Mapa comparativo PDF</button> <button class="btn btn-outline btn-sm" data-proc-order="'+esc(x.id)+'">Criar encomenda</button></td></tr>').join('')+'</tbody></table></div>':'<div class="empty">Ainda não existem cotações.</div>';
q?.querySelectorAll('[data-proc-order]').forEach(b=>b.addEventListener('click',()=>createOrder(b.dataset.procOrder)));
q?.querySelectorAll('[data-proc-quote-doc]').forEach(b=>b.addEventListener('click',()=>issueQuoteComparison(b.dataset.procQuoteDoc)));
const o=$('procOrderList');if(o)o.innerHTML=state.orders.length?'<div class="table-wrap"><table><thead><tr><th>N.º encomenda</th><th>Total</th><th>Estado</th><th></th></tr></thead><tbody>'+state.orders.map(x=>'<tr><td>'+esc(x.order_number)+'</td><td>'+fmt(x.total_amount)+' '+esc(x.currency_code)+'</td><td>'+esc(label(x.status))+'</td><td>'+(x.status==='draft'?'<button class="btn btn-outline btn-sm" data-proc-issue="'+esc(x.id)+'">Aprovar e emitir</button>':'<button class="btn btn-outline btn-sm" data-proc-order-doc="'+esc(x.id)+'">Ordem PDF</button>')+(['issued','partially_received'].includes(x.status)?'<button class="btn btn-outline btn-sm" data-proc-receive="'+esc(x.id)+'">Registar recepção</button>':'')+'</td></tr>').join('')+'</tbody></table></div>':'<div class="empty">Ainda não existem encomendas.</div>';
o?.querySelectorAll('[data-proc-issue]').forEach(b=>b.addEventListener('click',()=>approveOrder(b.dataset.procIssue)));
o?.querySelectorAll('[data-proc-order-doc]').forEach(b=>b.addEventListener('click',()=>issueOrderDocument(b.dataset.procOrderDoc)));
o?.querySelectorAll('[data-proc-receive]').forEach(b=>b.addEventListener('click',()=>receiveOrder(b.dataset.procReceive)));
}
async function load(){
bind();
const [f,d,r,s,q,o,oi]=await Promise.all([
A.supabase.schema('core').from('facilities').select('id,name').eq('organization_id',org()).order('name'),
A.supabase.schema('core').from('departments').select('id,name,facility_id').eq('organization_id',org()).order('name'),
hospital().from('procurement_requisitions').select('*').eq('organization_id',org()).order('created_at',{ascending:false}).limit(200),
pharmacy().from('suppliers').select('id,supplier_code,legal_name,tax_id,contact_name,phone,email,status').eq('organization_id',org()).order('legal_name').limit(500),
hospital().from('procurement_quotes').select('*').eq('organization_id',org()).order('created_at',{ascending:false}).limit(200),
hospital().from('procurement_orders').select('*').eq('organization_id',org()).order('created_at',{ascending:false}).limit(200),
hospital().from('procurement_order_items').select('*').eq('organization_id',org()).order('created_at',{ascending:true}).limit(1000)
]);
if(f.error)throw f.error;if(d.error)throw d.error;
state.facilities=f.data||[];state.departments=d.data||[];
state.requisitions=r.error?[]:(r.data||[]);state.suppliers=s.error?[]:(s.data||[]);state.quotes=q.error?[]:(q.data||[]).map(x=>({...x,supplier_name:state.suppliers.find(s=>s.id===x.supplier_id)?.legal_name||'Fornecedor'}));state.orders=o.error?[]:(o.data||[]);state.orderItems=oi.error?[]:(oi.data||[]);
fillOptions();renderLists();
if(r.error)toast('Sem acesso à lista de requisições: '+r.error.message,'error');
if(s.error)toast('Sem acesso ao cadastro de fornecedores: '+s.error.message,'error');
}
async function reviewRequisition(id){try{const {error}=await A.supabase.rpc('api_review_procurement_requisition',{p_organization_id:org(),p_requisition_id:id,p_decision:'approve',p_note:null});if(error)throw error;toast('Requisição aprovada.');try{await issueApprovalDocument(id);}catch(docError){toast('A requisição foi aprovada, mas o documento não foi emitido: '+docError.message,'error');}await load();}catch(e){toast(e.message||'Falha na aprovação.','error');}}
async function registerQuote(id){try{
const req=state.requisitions.find(x=>x.id===id);if(!req)throw new Error('Requisição não encontrada.');
const supplierCode=prompt('Código do fornecedor (cadastro partilhado):');if(!supplierCode)return;
const supplier=state.suppliers.find(x=>x.supplier_code.toLowerCase()===supplierCode.trim().toLowerCase());if(!supplier)throw new Error('Fornecedor não encontrado.');
const {data:items,error}=await hospital().from('procurement_requisition_items').select('id,quantity').eq('organization_id',org()).eq('requisition_id',id).order('line_number');if(error)throw error;if(!items?.length)throw new Error('A requisição não tem linhas.');
const quoteItems=[];
for(const item of items){const price=Number(prompt('Preço unitário (AOA) — linha '+(quoteItems.length+1)+':','0'));if(!Number.isFinite(price)||price<0)throw new Error('Preço inválido.');quoteItems.push({requisition_item_id:item.id,quantity:item.quantity,unit_price:price,tax_rate:0});}
const quoteNo=prompt('Referência da cotação do fornecedor:','')||null;
const currency=prompt('Moeda da proposta (AOA, USD ou EUR):',req.currency_code||'AOA');if(!['AOA','USD','EUR'].includes((currency||'').toUpperCase()))throw new Error('Moeda inválida.');
const delivery=prompt('Prazo de entrega em dias (opcional):','');const deliveryDays=delivery?Number(delivery):null;if(deliveryDays!==null&&(!Number.isInteger(deliveryDays)||deliveryDays<0))throw new Error('Prazo de entrega inválido.');
const payment=prompt('Condições de pagamento (opcional):','')||null;
const {error:rpcError}=await A.supabase.rpc('api_create_procurement_quote',{p_organization_id:org(),p_requisition_id:id,p_supplier_id:supplier.id,p_quote_number:quoteNo,p_currency_code:currency.toUpperCase(),p_valid_until:null,p_delivery_days:deliveryDays,p_payment_terms:payment,p_notes:null,p_items:quoteItems});if(rpcError)throw rpcError;toast('Cotação registada.');await load();
}catch(e){toast(e.message||'Falha ao registar cotação.','error');}}
async function createOrder(id){try{const {error}=await A.supabase.rpc('api_create_order_from_quote',{p_organization_id:org(),p_quote_id:id,p_expected_delivery_date:null,p_payment_terms:null,p_delivery_terms:null,p_notes:null});if(error)throw error;toast('Encomenda criada em estado de rascunho.');await load();}catch(e){toast(e.message||'Falha ao criar encomenda.','error');}}
async function approveOrder(id){try{const {error}=await A.supabase.rpc('api_approve_procurement_order',{p_organization_id:org(),p_order_id:id,p_decision:'approve',p_note:null});if(error)throw error;toast('Encomenda aprovada.');try{await issueOrderDocument(id);}catch(docError){toast('Encomenda aprovada, mas o PDF não foi emitido: '+docError.message,'error');}await load();}catch(e){toast(e.message||'Falha ao aprovar encomenda.','error');}}
async function receiveOrder(id){try{
const noteInput=prompt('Referência da guia de remessa ou referência interna de recepção (obrigatória):','');
if(noteInput===null)return;
if(noteInput.trim().length<3)throw new Error('Indique uma referência de recepção com pelo menos 3 caracteres.');
const note=noteInput.trim().toUpperCase();
const {data:existing,error:existingError}=await hospital().from('procurement_receipts').select('id,receipt_number,status').eq('organization_id',org()).eq('order_id',id).eq('delivery_note_reference',note).maybeSingle();
if(existingError)throw existingError;
if(existing){
 toast('A referência '+note+' já corresponde à recepção '+existing.receipt_number+'. Não foram repetidos movimentos.');
 await load();return;
}
const {data:items,error}=await hospital().from('procurement_order_items').select('id,quantity_ordered,quantity_received').eq('organization_id',org()).eq('order_id',id);if(error)throw error;
const pending=(items||[]).filter(x=>Number(x.quantity_ordered)>Number(x.quantity_received));if(!pending.length)throw new Error('Não existem quantidades pendentes.');
const received=[];
for(const item of pending){const max=Number(item.quantity_ordered)-Number(item.quantity_received);const raw=prompt('Quantidade recebida (máx. '+max+'). Deixe vazio para ignorar esta linha:',''+max);if(raw===null||raw.trim()==='')continue;const qty=Number(raw);if(!Number.isFinite(qty)||qty<=0||qty>max)throw new Error('Quantidade inválida.');received.push({order_item_id:item.id,quantity_received:qty,condition:'good'});}
if(!received.length)throw new Error('Não indicou quantidades para recepção.');
const {data:receipt,error:rpcError}=await A.supabase.rpc('api_receive_procurement_order',{p_organization_id:org(),p_order_id:id,p_delivery_note_reference:note,p_notes:null,p_items:received});if(rpcError)throw rpcError;
if(receipt?.status==='already_processed'){
 toast('Esta recepção já estava registada. Não foram repetidos movimentos, documentos ou registos patrimoniais.');
}else{
 toast('Recepção registada.');try{await issueReceiptDocument(receipt.id);}catch(docError){toast('Recepção guardada, mas o auto PDF não foi emitido: '+docError.message,'error');}
 for(const line of received){const item=state.orderItems.find(x=>x.id===line.order_item_id);if(!item)continue;if(Number(item.quantity_ordered)!==1||Number(line.quantity_received)!==1){toast('A linha "'+item.item_description+'" tem mais de uma unidade. Para património individual, divida a encomenda em linhas unitárias antes da recepção.','error');continue;}if(item.asset_id)continue;if(confirm('Registar "'+item.item_description+'" como bem patrimonial?')){try{await registerReceivedAsset(item);}catch(assetError){toast('Recepção concluída; não foi possível registar o bem patrimonial: '+assetError.message,'error');}}}
}
await load();
}catch(e){toast(e.message||'Falha na recepção.','error');}}


async function issueDocument(code,resourceType,id,content){
const result=await A.issueDocument({p_organization_id:org(),p_document_code:code,p_patient_id:null,p_related_resource_type:resourceType,p_related_resource_id:id,p_content:content});
await A.printIssuedDocument(result);toast('Documento '+result.document_number+' emitido e arquivado.');return result;
}
async function issueQuoteComparison(id){
try{
const q=state.quotes.find(x=>x.id===id);if(!q)throw new Error('Cotação não encontrada.');
const all=state.quotes.filter(x=>x.requisition_id===q.requisition_id);
const supplierMap=new Map(state.suppliers.map(s=>[s.id,s.legal_name]));
const rows=[];
for(const quote of all){const {data:items,error}=await hospital().from('procurement_quote_items').select('*').eq('organization_id',org()).eq('quote_id',quote.id);if(error)throw error;rows.push({supplier:supplierMap.get(quote.supplier_id)||'Fornecedor',reference:quote.quote_number||'—',currency:quote.currency_code,subtotal:quote.subtotal,tax:quote.tax_total,total:quote.total_amount,delivery_days:quote.delivery_days,payment_terms:quote.payment_terms,items:items||[]});}
const req=state.requisitions.find(x=>x.id===q.requisition_id);
await issueDocument('PURCHASE_COMPARATIVE_MAP','procurement_requisition',q.requisition_id,{document_title:'Mapa comparativo de propostas',request_code:req?.request_code||'',purchase_request:req?.title||'',suppliers:rows.map(x=>x.supplier+' — '+x.reference).join('\n'),price_comparison:rows.map(x=>x.supplier+': '+fmt(x.total)+' '+x.currency+'; entrega: '+(x.delivery_days??'—')+' dias; pagamento: '+(x.payment_terms||'—')).join('\n'),technical_evaluation:'Comparação documental das propostas recebidas.',recommendation:'A selecção final deve ser fundamentada e validada pelo responsável competente.',quotes:rows});
}catch(e){toast(e.message||'Falha ao emitir mapa comparativo.','error');}
}
async function issueApprovalDocument(id){
const x=state.requisitions.find(r=>r.id===id);if(!x)return;
await issueDocument('PURCHASE_APPROVAL','procurement_requisition',id,{document_title:'Parecer e autorização de compra',purchase_request:x.request_code+' — '+x.title,budget_availability:'A validar pela área financeira / cabimentação.',approval_decision:'Aprovada',conditions:x.rejection_reason||'',approved_by:A.currentUser?.email||'Responsável autorizado',justification:x.justification,estimated_total:x.estimated_total,currency:x.currency_code});
}
async function issueOrderDocument(id){
const x=state.orders.find(r=>r.id===id);if(!x)return;
const items=state.orderItems.filter(i=>i.order_id===id);
const {data:supplier}=await pharmacy().from('suppliers').select('legal_name,tax_id').eq('id',x.supplier_id).single();
await issueDocument('PURCHASE_ORDER','procurement_order',id,{document_title:'Ordem de compra ao fornecedor',order_number:x.order_number,supplier:supplier?.legal_name||'—',supplier_tax_id:supplier?.tax_id||'—',items:items.map(i=>({description:i.item_description,quantity:i.quantity_ordered,unit:i.unit_of_measure,unit_price:i.unit_price,tax_rate:i.tax_rate,total:i.line_total})),items_detail:items.map((i,n)=>(n+1)+'. '+i.item_description+' — '+i.quantity_ordered+' '+i.unit_of_measure+' × '+fmt(i.unit_price)+' = '+fmt(i.line_total)+' '+x.currency_code).join('\n'),delivery_terms:x.delivery_terms||'Conforme acordo com o fornecedor',payment_terms:x.payment_terms||'Conforme proposta aprovada',approved_reference:x.order_number,customer_name:supplier?.legal_name||'Fornecedor',customer_nif:supplier?.tax_id||'—',subtotal:x.subtotal,tax_total:x.tax_total,discount_total:0,total_amount:x.total_amount,currency:x.currency_code});
}
async function issueReceiptDocument(id){
const {data:r,error}=await hospital().from('procurement_receipts').select('*').eq('organization_id',org()).eq('id',id).single();if(error)throw error;
const {data:items,error:ie}=await hospital().from('procurement_receipt_items').select('*').eq('organization_id',org()).eq('receipt_id',id);if(ie)throw ie;
const {data:o}=await hospital().from('procurement_orders').select('order_number,supplier_id,currency_code').eq('organization_id',org()).eq('id',r.order_id).single();
const {data:s}=await pharmacy().from('suppliers').select('legal_name').eq('id',o.supplier_id).single();
await issueDocument('PURCHASE_RECEIPT','procurement_receipt',id,{document_title:'Auto de recepção e conferência de bens',receipt_number:r.receipt_number,purchase_order:o.order_number,supplier:s?.legal_name||'—',received_items:items.map(i=>({quantity:i.quantity_received,condition:i.condition,notes:i.notes})),received_items_detail:items.map((i,n)=>(n+1)+'. Quantidade: '+i.quantity_received+' — Estado: '+i.condition+(i.notes?' — '+i.notes:'')).join('\n'),divergences:items.filter(i=>i.condition!=='good').map(i=>i.condition+': '+(i.notes||'')).join('\n')||'Sem divergências registadas.',received_by:A.currentUser?.email||'Utilizador autenticado',receipt_date:r.received_at,delivery_note_reference:r.delivery_note_reference});
}
async function registerReceivedAsset(item){
if(Number(item.quantity_ordered)!==1)throw new Error('Para inventário individual, cada equipamento deve ser uma linha de encomenda com quantidade 1.');
const code=prompt('Código patrimonial a atribuir:');if(!code)return;
const name=prompt('Designação patrimonial:',item.item_description);if(!name)return;
const categories=[['medical_equipment','Equipamento médico'],['it_equipment','Informática'],['furniture','Mobiliário'],['building_infrastructure','Instalações'],['vehicle','Viatura'],['power_equipment','Energia / gerador'],['other','Outro']];
const choice=prompt('Categoria: '+categories.map((x,i)=>(i+1)+'. '+x[1]).join(' | '),'1');const category=categories[Number(choice)-1]?.[0];if(!category)throw new Error('Categoria inválida.');
const serial=prompt('Número de série (opcional):','')||null;const location=prompt('Localização (opcional):','')||null;
const {data,error}=await A.supabase.rpc('api_register_received_procurement_asset',{p_organization_id:org(),p_order_item_id:item.id,p_asset_code:code,p_asset_name:name,p_category:category,p_department_id:null,p_location_label:location,p_serial_number:serial,p_barcode:null,p_warranty_end:null,p_invoice_reference:null});
if(error)throw error;toast('Bem '+data.asset_code+' registado no património.');
}
async function submitRequest(e){
e.preventDefault();const b=e.submitter;if(b)b.disabled=true;
try{
const lines=collectRequestLines();if(!lines.length||lines.some(x=>!x.item_description||!Number.isFinite(x.quantity)||x.quantity<=0||!Number.isFinite(x.estimated_unit_cost)||x.estimated_unit_cost<0))throw new Error('Verifique a descrição, quantidade e custo de cada linha.');
const args={p_organization_id:org(),p_facility_id:val('prFacility'),p_department_id:val('prDepartment'),p_request_type:val('prType'),p_title:val('prTitle'),p_justification:val('prJustification'),p_priority:val('prPriority'),p_needed_by:val('prNeededBy')||null,p_currency_code:val('prCurrency'),p_items:lines,p_cost_center:val('prCostCenter')||null,p_notes:val('prNotes')||null};
const {data,error}=await A.supabase.rpc('api_create_procurement_requisition_multi',args);if(error)throw error;
e.target.reset();$('procReqLines').innerHTML='';addRequestLine();fillOptions();toast('Requisição '+data.request_code+' submetida com '+data.line_count+' linha(s).');await load();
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
const itemSummary=(items||[]).map((i,n)=>(n+1)+'. '+i.item_description+' — '+i.quantity+' '+i.unit_of_measure+' × '+fmt(i.estimated_unit_cost)+' = '+fmt(i.estimated_line_total)+' '+x.currency_code).join('\n');
const content={document_title:'Pedido de compra',requisition_number:x.request_code,request_code:x.request_code,request_type:label(x.request_type),title:x.title,justification:x.justification,priority:label(x.priority),status:label(x.status),facility:facility?.name||'—',department:department?.name||'—',needed_by:x.needed_by||'—',estimated_total:x.estimated_total,currency:x.currency_code,items:itemSummary,items_detail:itemSummary,technical_specification:(items||[]).map(i=>i.specification).filter(Boolean).join('\n')||'Não especificada',delivery_location:(facility?.name||'Unidade')+' — '+(department?.name||'Departamento')};
const result=await A.issueDocument({p_organization_id:org(),p_document_code:'PURCHASE_REQUEST',p_patient_id:null,p_related_resource_type:'procurement_requisition',p_related_resource_id:id,p_content:content});
await A.printIssuedDocument(result);toast('Pedido emitido e arquivado no centro documental.');
}catch(err){toast(err.message||'Falha na emissão do pedido. Verifique as permissões documentais.','error');}
}
function bind(){
if($('procReqLines')&&!$('procReqLines').querySelector('.proc-req-line'))addRequestLine();
const once=(id,event,fn)=>{const el=$(id);if(el&&el.dataset.procBound!=='1'){el.dataset.procBound='1';el.addEventListener(event,fn);}};
once('procRequestForm','submit',submitRequest);once('procSupplierForm','submit',submitSupplier);once('procAddLine','click',addRequestLine);once('procRefresh','click',()=>load().catch(e=>toast(e.message,'error')));
once('procTabRequests','click',()=>{$('procRequestsPanel').classList.remove('hidden');$('procSuppliersPanel').classList.add('hidden');});
once('procTabSuppliers','click',()=>{$('procSuppliersPanel').classList.remove('hidden');$('procRequestsPanel').classList.add('hidden');});
}
window.NOVA_ProcurementModule={render,load,bind};
})();