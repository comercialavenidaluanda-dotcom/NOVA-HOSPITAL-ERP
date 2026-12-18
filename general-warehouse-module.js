(()=> {
'use strict';
const A=window.NOVA_ERP_API;if(!A)throw new Error('NOVA ERP bridge indisponível.');
const $=A.$,esc=A.esc,toast=A.toast,org=()=>A.org(),h=()=>A.supabase.schema('hospital'),c=()=>A.supabase.schema('core');
let state={categories:[],items:[],locations:[],lots:[],facilities:[],departments:[],orderItems:[],receipts:[],requisitions:[],requisitionItems:[],transfers:[],transferItems:[],counts:[],countItems:[]};
const fmt=v=>new Intl.NumberFormat('pt-AO',{maximumFractionDigits:3}).format(Number(v)||0);
const val=id=>($(id)?.value||'').trim();
const options=(rows,placeholder,fn)=>'<option value="">'+placeholder+'</option>'+rows.map(fn).join('');
function render(){
return A.pageHead('Armazém Geral','Materiais de consumo institucional, expediente, limpeza, rouparia, informática consumível e peças de manutenção. Medicamentos, reagentes e activos permanecem nos seus módulos próprios.')+
'<div class="grid" id="gwKpis"></div><div class="panel"><div class="toolbar"><button class="btn btn-outline" id="gwRefresh" type="button">Actualizar</button><span class="small muted">Stock geral · dados da instituição · AOA</span></div><div id="gwStatus" class="notice">A carregar dados do armazém…</div></div>'+
'<div class="grid"><section class="panel"><h2>Categorias</h2><form id="gwCategoryForm"><div class="field"><label>Código *</label><input id="gwCategoryCode" required maxlength="40"></div><div class="field"><label>Designação *</label><input id="gwCategoryName" required maxlength="120"></div><button class="btn btn-primary">Criar categoria</button></form><div id="gwCategoryList"></div></section>'+
'<section class="panel"><h2>Novo artigo</h2><form id="gwItemForm"><div class="form-grid"><div class="field"><label>Categoria *</label><select id="gwItemCategory" required></select></div><div class="field"><label>SKU / código interno *</label><input id="gwSku" required maxlength="60"></div><div class="field"><label>Designação *</label><input id="gwItemName" required maxlength="200"></div><div class="field"><label>Código de barras</label><input id="gwBarcode" maxlength="128"></div><div class="field"><label>Tipo</label><select id="gwItemType"><option value="consumable">Consumível</option><option value="office">Material de escritório</option><option value="it_consumable">Consumível de informática</option><option value="cleaning">Limpeza e higiene</option><option value="linen">Rouparia</option><option value="maintenance_part">Peças de manutenção</option><option value="other">Outro</option></select></div><div class="field"><label>Unidade de medida *</label><input id="gwUnit" value="un" required maxlength="30"></div><div class="field"><label>Fabricante</label><input id="gwManufacturer" maxlength="120"></div><div class="field"><label>Stock mínimo</label><input id="gwMinimum" type="number" min="0" step="0.001" value="0"></div><div class="field"><label>Quantidade de reposição</label><input id="gwReorder" type="number" min="0" step="0.001" value="0"></div></div><div class="toolbar"><label><input type="checkbox" id="gwTracksLot"> Controla lote</label><label><input type="checkbox" id="gwTracksExpiry"> Controla validade</label></div><button class="btn btn-primary">Guardar artigo</button></form></section></div>'+
'<section class="panel"><h2>Armazéns e localizações</h2><form id="gwLocationForm"><div class="form-grid"><div class="field"><label>Unidade hospitalar *</label><select id="gwFacility" required></select></div><div class="field"><label>Departamento (opcional)</label><select id="gwDepartment"></select></div><div class="field"><label>Código *</label><input id="gwLocationCode" required maxlength="40"></div><div class="field"><label>Nome *</label><input id="gwLocationName" required maxlength="160"></div><div class="field"><label>Tipo</label><select id="gwLocationType"><option value="central">Armazém central</option><option value="unit">Armazém da unidade</option><option value="department">Armazém departamental</option><option value="quarantine">Quarentena</option></select></div></div><button class="btn btn-primary">Criar localização</button></form><div id="gwLocations"></div></section>'+
'<section class="panel"><h2>Classificar linhas de encomenda</h2><p class="small muted">Cada linha deve ser encaminhada para Armazém Geral, Farmácia, Diagnóstico, Património ou Serviço antes da recepção.</p><div id="gwOrderItems"></div><form id="gwClassifyForm"><div class="form-grid"><div class="field"><label>Linha de encomenda *</label><select id="gwOrderItem" required></select></div><div class="field"><label>Destino *</label><select id="gwDestination"><option value="general_stock">Armazém Geral</option><option value="pharmacy">Farmácia</option><option value="diagnostics">Diagnóstico</option><option value="asset">Património</option><option value="service">Serviço</option></select></div><div class="field"><label>Artigo do Armazém Geral</label><select id="gwClassifiedItem"></select></div><div class="field"><label>Local de destino</label><select id="gwClassifiedLocation"></select></div></div><button class="btn btn-primary">Guardar classificação</button></form></section>'+
'<section class="panel"><h2>Recepção de compras para stock geral</h2><p class="small muted">Só são recebidas linhas confirmadas, classificadas para stock geral e em boas condições. A operação cria o lote e o movimento de entrada.</p><form id="gwReceiptForm"><div class="form-grid"><div class="field"><label>Linha de recepção *</label><select id="gwReceiptItem" required></select></div><div class="field"><label>Armazém de destino *</label><select id="gwReceiptLocation" required></select></div><div class="field"><label>Número do lote</label><input id="gwLotNumber" maxlength="100"></div><div class="field"><label>Validade</label><input id="gwExpiry" type="date"></div><div class="field"><label>Custo unitário (AOA)</label><input id="gwUnitCost" type="number" min="0" step="0.01" value="0"></div></div><button class="btn btn-primary">Confirmar entrada no Armazém Geral</button></form></section>'+
'<section class="panel"><h2>Reconciliação de recepções por destino</h2><p class="small muted">Acompanhamento das linhas de recepção confirmadas encaminhadas para Farmácia, Diagnóstico, Património ou Serviço. Esta grelha não declara que o destino já recebeu o artigo; a confirmação cruzada depende dos adaptadores seguros ainda em implementação.</p><div id="gwExternalReceiptSummary" class="grid"></div><div id="gwExternalReceiptQueue"></div></section>'+
'<div class="grid"><section class="panel"><h2>Requisições internas</h2><p class="small muted">Pedidos dos serviços, com aprovação e entrega controlada por lote.</p><form id="gwReqForm"><div class="form-grid"><div class="field"><label>Unidade *</label><select id="gwReqFacility" required></select></div><div class="field"><label>Departamento *</label><select id="gwReqDepartment" required></select></div><div class="field"><label>Número *</label><input id="gwReqNumber" required maxlength="60"></div><div class="field"><label>Prioridade</label><select id="gwReqPriority"><option value="normal">Normal</option><option value="low">Baixa</option><option value="high">Alta</option><option value="critical">Crítica</option></select></div><div class="field"><label>Finalidade *</label><input id="gwReqPurpose" required minlength="3" maxlength="500"></div><div class="field"><label>Artigo *</label><select id="gwReqItem" required></select></div><div class="field"><label>Quantidade *</label><input id="gwReqQty" type="number" min="0.001" step="0.001" required></div><div class="field"><label>Data pretendida</label><input id="gwReqDate" type="date"></div></div><button class="btn btn-primary">Criar e submeter requisição</button></form><div id="gwRequisitions"></div></section><section class="panel"><h2>Transferências entre armazéns</h2><p class="small muted">Transferências dentro da mesma unidade. A expedição reduz o lote de origem e a recepção cria o movimento no destino.</p><form id="gwTransferForm"><div class="form-grid"><div class="field"><label>Unidade *</label><select id="gwTransferFacility" required></select></div><div class="field"><label>Número *</label><input id="gwTransferNumber" required maxlength="60"></div><div class="field"><label>Origem *</label><select id="gwTransferSource" required></select></div><div class="field"><label>Destino *</label><select id="gwTransferDestination" required></select></div><div class="field"><label>Lote de origem *</label><select id="gwTransferLot" required></select></div><div class="field"><label>Quantidade *</label><input id="gwTransferQty" type="number" min="0.001" step="0.001" required></div><div class="field"><label>Motivo *</label><input id="gwTransferReason" required minlength="3" maxlength="500"></div></div><button class="btn btn-primary">Criar transferência</button></form><div id="gwTransfers"></div></section></div>'+
'<section class="panel"><h2>Inventário físico e ajustes</h2><p class="small muted">A contagem regista o saldo de referência por lote. Divergências só são aplicadas depois de revisão e aprovação por outro utilizador.</p><form id="gwCountForm"><div class="form-grid"><div class="field"><label>Unidade *</label><select id="gwCountFacility" required></select></div><div class="field"><label>Armazém *</label><select id="gwCountLocation" required></select></div><div class="field"><label>Número do inventário *</label><input id="gwCountNumber" required maxlength="60"></div><div class="field"><label>Observações</label><input id="gwCountNotes" maxlength="500"></div></div><button class="btn btn-primary">Abrir inventário físico</button></form><div id="gwCounts"></div><div id="gwCountLines"></div></section>'+
'<section class="panel"><h2>Alertas de stock, validade e quarentena</h2><div id="gwStockAlerts"></div></section>'+
'<section class="panel"><h2>Posição de stock</h2><div class="toolbar"><input id="gwSearch" type="search" placeholder="Pesquisar por SKU, artigo ou código de barras"><button class="btn btn-outline" id="gwStockReportPreview" type="button">Pré-visualizar relatório</button><button class="btn btn-primary" id="gwStockReportIssue" type="button">Emitir relatório PDF</button></div><div id="gwStockList"></div></section>'+
'<section class="panel"><h2>Histórico de movimentos</h2><p class="small muted">Cada guia é emitida a partir do movimento confirmado e fica arquivada no Centro Documental institucional.</p><div id="gwMovements"></div></section>';
}
function table(host,headers,rows,empty){const el=$(host);if(!el)return;el.innerHTML=rows.length?'<div class="table-wrap"><table><thead><tr>'+headers.map(x=>'<th>'+x+'</th>').join('')+'</tr></thead><tbody>'+rows.join('')+'</tbody></table></div>':'<div class="empty">'+empty+'</div>';}

function documentActions(kind,id){
 return '<button type="button" class="btn btn-outline small" data-gw-doc-preview="'+esc(kind)+'" data-gw-doc-id="'+esc(id)+'">Pré-visualizar</button> <button type="button" class="btn btn-primary small" data-gw-doc-issue="'+esc(kind)+'" data-gw-doc-id="'+esc(id)+'">Emitir PDF</button>';
}
function buildWarehouseDocument(kind,id){
 const now=new Date().toISOString(),user=A.currentUser||{},lines=[];
 const facilityName=id=>state.facilities.find(x=>x.id===id)?.name||'—';
 const locationName=id=>state.locations.find(x=>x.id===id)?.location_name||'—';
 const itemName=id=>{const x=state.items.find(y=>y.id===id);return x?x.item_name+' ('+x.sku+')':'Artigo';};
 let code,title,resourceType,resourceId=id,content={};
 if(kind==='movement'){
  const m=state.movements.find(x=>x.id===id);if(!m)throw new Error('Movimento não encontrado.');
  const lot=state.lots.find(x=>x.id===m.lot_id),item=state.items.find(x=>x.id===m.item_id);
  const map={receipt:['GENERAL_STOCK_RECEIPT','Guia de entrada de materiais'],issue:['GENERAL_STOCK_ISSUE','Guia de saída de materiais'],return:['GENERAL_STOCK_RETURN','Guia de devolução de materiais'],quarantine:['GENERAL_STOCK_QUARANTINE','Auto de quarentena'],release_quarantine:['GENERAL_STOCK_QUARANTINE','Auto de libertação de quarentena'],adjustment_in:['GENERAL_STOCK_ADJUSTMENT','Auto de regularização de stock'],adjustment_out:['GENERAL_STOCK_ADJUSTMENT','Auto de regularização de stock']};
  if(!map[m.movement_type])throw new Error('Este movimento é documentado através da guia de transferência ou do inventário.');
  [code,title]=map[m.movement_type];resourceType='general_stock_movement';
  const source=m.source_id?state.movements.find(x=>x.id===m.source_id):null;
  content={
   movement_reference:m.id,facility:facilityName(m.facility_id),warehouse:locationName(m.location_id),
   item:itemName(m.item_id),lot_number:lot?.lot_number||'—',expiry_date:lot?.expiry_date||'—',
   quantity:fmt(Math.abs(Number(m.quantity_delta))),unit_of_measure:item?.unit_of_measure||'un',
   movement_type:m.movement_type,source_reference:(m.source_type||'')+(m.source_id?' · '+m.source_id:''),
   source_issue_reference:source?source.id:'—',operation:m.movement_type==='release_quarantine'?'Libertação de quarentena':m.movement_type==='quarantine'?'Colocação em quarentena':m.movement_type,
   reason:m.reason||'—',issued_by:user.email||'Utilizador autorizado',movement_date:new Date(m.occurred_at).toLocaleString('pt-AO')
  };
 } else if(kind==='requisition'){
  const r=state.requisitions.find(x=>x.id===id);if(!r)throw new Error('Requisição não encontrada.');
  [code,title]=['GENERAL_STOCK_REQUISITION','Requisição interna de materiais'];resourceType='general_stock_requisition';
  const rs=state.requisitionItems.filter(x=>x.requisition_id===id);
  content={request_number:r.request_number,facility:facilityName(r.facility_id),requesting_department:state.departments.find(x=>x.id===r.department_id)?.name||'—',priority:r.priority,purpose:r.purpose,requested_for:r.requested_for||'—',status:r.status,lines_text:rs.map(x=>itemName(x.item_id)+' | Pedido: '+fmt(x.quantity_requested)+' '+x.unit_of_measure+' | Aprovado: '+fmt(x.quantity_approved)+' | Entregue: '+fmt(x.quantity_fulfilled)).join('\n'),requested_by:r.requested_by,approved_by:r.approved_by||'—'};
 } else if(kind==='transfer'){
  const t=state.transfers.find(x=>x.id===id);if(!t)throw new Error('Transferência não encontrada.');
  [code,title]=['GENERAL_STOCK_TRANSFER','Guia de transferência entre armazéns'];resourceType='general_stock_transfer';
  const ts=state.transferItems.filter(x=>x.transfer_id===id);
  content={transfer_number:t.transfer_number,facility:facilityName(t.facility_id),source_warehouse:locationName(t.source_location_id),destination_warehouse:locationName(t.destination_location_id),status:t.status,reason:t.reason,lines_text:ts.map(x=>{const lot=state.lots.find(l=>l.id===x.source_lot_id);return itemName(x.item_id)+' | Lote: '+(lot?.lot_number||'—')+' | Solicitado: '+fmt(x.quantity_requested)+' | Aprovado: '+fmt(x.quantity_approved)+' | Recebido: '+fmt(x.quantity_received);}).join('\n'),dispatched_at:t.dispatched_at?new Date(t.dispatched_at).toLocaleString('pt-AO'):'—',received_at:t.received_at?new Date(t.received_at).toLocaleString('pt-AO'):'—',requested_by:t.requested_by,approved_by:t.approved_by||'—'};
 } else if(kind==='count'||kind==='adjustment'){
  const x=state.counts.find(y=>y.id===id);if(!x)throw new Error('Inventário não encontrado.');
  if(kind==='adjustment'&&x.status!=='posted')throw new Error('O auto de regularização só pode ser emitido depois de os ajustes terem sido aplicados.');
  [code,title]=kind==='count'?['GENERAL_STOCK_COUNT','Folha de inventário físico']:['GENERAL_STOCK_ADJUSTMENT','Auto de divergências e regularização de stock'];
  resourceType='general_stock_count';
  const cs=state.countItems.filter(y=>y.count_id===id);
  content={count_number:x.count_number,facility:facilityName(x.facility_id),warehouse:locationName(x.location_id),status:x.status,notes:x.notes||'—',review_notes:x.review_notes||'—',lines_text:cs.map(y=>{const lot=state.lots.find(l=>l.id===y.lot_id);return itemName(y.item_id)+' | Lote: '+(lot?.lot_number||'—')+' | Sistema: '+fmt(y.expected_quantity)+' | Contado: '+(y.counted_quantity===null?'Por contar':fmt(y.counted_quantity))+' | Diferença: '+(y.counted_quantity===null?'—':fmt(y.variance_quantity));}).join('\n'),posted_at:x.posted_at?new Date(x.posted_at).toLocaleString('pt-AO'):'—',posted_by:x.posted_by||'—'};
 } else if(kind==='position'){
  [code,title]=['GENERAL_STOCK_POSITION','Relatório de posição de stock do Armazém Geral'];resourceType='general_stock_snapshot';resourceId=null;
  const ls=state.lots.map(l=>({lot:l,item:state.items.find(i=>i.id===l.item_id),location:state.locations.find(z=>z.id===l.location_id)}));
  content={report_period:new Date(now).toLocaleString('pt-AO'),warehouse_filter:'Todos os armazéns autorizados',total_lots:ls.length,total_quantity:fmt(ls.reduce((a,x)=>a+Number(x.lot.quantity_on_hand),0)),lines_text:ls.map(x=>x.item?.item_name+' | '+(x.item?.sku||'')+' | '+(x.location?.location_name||'—')+' | Lote: '+(x.lot.lot_number||'—')+' | Físico: '+fmt(x.lot.quantity_on_hand)+' | Reservado: '+fmt(x.lot.quantity_reserved)+' | Quarentena: '+fmt(x.lot.quantity_quarantine)+' | Disponível: '+fmt(Number(x.lot.quantity_on_hand)-Number(x.lot.quantity_reserved)-Number(x.lot.quantity_quarantine))+' | Validade: '+(x.lot.expiry_date||'—')).join('\n')};
 } else throw new Error('Tipo de documento não suportado.');
 return {code,title,resourceType,resourceId,content:{document_title:title,origin_module:'inventory',...content},now};
}
async function runWarehouseDocument(kind,id,preview){
 const d=buildWarehouseDocument(kind,id);
 const snapshot={document_name:d.title,issued_at:d.now,template_config:{show_header:true,show_footer:true,show_signature:false},paper_size:'A4',orientation:'portrait',institution:{header_title:'Pré-visualização',footer_text:'RASCUNHO — NÃO EMITIDO'},content:d.content};
 if(preview){await A.printIssuedDocument({document_code:d.code,document_number:'RASCUNHO — NÃO EMITIDO',issued_at:d.now,content_snapshot:snapshot});return;}
 if(!confirm('Emitir e arquivar "'+d.title+'"? Será atribuído um número institucional.'))return;
 const issued=await A.issueDocument({p_organization_id:org(),p_document_code:d.code,p_patient_id:null,p_related_resource_type:d.resourceType,p_related_resource_id:d.resourceId,p_content:d.content});
 if(!issued?.document_number)throw new Error('O motor documental não confirmou a emissão. Verifique o arquivo antes de repetir.');
 toast('Documento emitido e arquivado: '+issued.document_number);await A.printIssuedDocument(issued);
}

function renderData(){
const activeLots=state.lots.filter(x=>Number(x.quantity_on_hand||0)>0).length,low=state.items.filter(x=>Number(x.minimum_stock||0)>0&&state.lots.filter(l=>l.item_id===x.id).reduce((a,l)=>a+Number(l.quantity_on_hand||0),0)<=Number(x.minimum_stock||0)).length;
$('gwKpis').innerHTML=A.stat('Artigos',state.items.length,'Catálogo geral')+A.stat('Armazéns',state.locations.length,'Localizações activas')+A.stat('Lotes com saldo',activeLots,'Lotes disponíveis ou em quarentena')+A.stat('Artigos no mínimo',low,'Necessitam de reposição');
$('gwStatus').textContent='Dados carregados. Não são criados saldos iniciais automaticamente.';
$('gwCategoryList').innerHTML=state.categories.length?'<ul>'+state.categories.map(x=>'<li>'+esc(x.category_code)+' — '+esc(x.category_name)+'</li>').join('')+'</ul>':'<div class="empty">Sem categorias. Crie a primeira categoria.</div>';
$('gwItemCategory').innerHTML=options(state.categories.filter(x=>x.is_active),'Seleccione categoria',x=>'<option value="'+esc(x.id)+'">'+esc(x.category_name)+'</option>');
$('gwFacility').innerHTML=options(state.facilities,'Seleccione unidade',x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>');
$('gwCountFacility').innerHTML=options(state.facilities,'Seleccione unidade',x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>');
$('gwCountLocation').innerHTML=options(state.locations,'Seleccione armazém',x=>'<option value="'+esc(x.id)+'">'+esc(x.location_code)+' · '+esc(x.location_name)+'</option>');

$('gwReqFacility').innerHTML=options(state.facilities,'Seleccione unidade',x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>');
$('gwTransferFacility').innerHTML=options(state.facilities,'Seleccione unidade',x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>');
$('gwReqDepartment').innerHTML=options(state.departments,'Seleccione departamento',x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>');
$('gwReqItem').innerHTML=options(state.items.filter(x=>x.is_active),'Seleccione artigo',x=>'<option value="'+esc(x.id)+'">'+esc(x.sku)+' · '+esc(x.item_name)+' ('+esc(x.unit_of_measure)+')</option>');
$('gwTransferSource').innerHTML=loc;$('gwTransferDestination').innerHTML=loc;
$('gwTransferLot').innerHTML=options(state.lots.filter(x=>x.status==='available'&&Number(x.quantity_on_hand)-Number(x.quantity_reserved)-Number(x.quantity_quarantine)>0),'Seleccione lote disponível',x=>'<option value="'+esc(x.id)+'">'+esc(state.items.find(i=>i.id===x.item_id)?.item_name||'Artigo')+' · '+esc(x.lot_number||'Sem lote')+' · disponível '+fmt(Number(x.quantity_on_hand)-Number(x.quantity_reserved)-Number(x.quantity_quarantine))+'</option>');

$('gwDepartment').innerHTML=options(state.departments,'Sem departamento',x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>');
const loc=options(state.locations,'Seleccione localização',x=>'<option value="'+esc(x.id)+'">'+esc(x.location_code)+' · '+esc(x.location_name)+'</option>');
$('gwClassifiedItem').innerHTML=options(state.items.filter(x=>x.is_active),'Seleccione artigo',x=>'<option value="'+esc(x.id)+'">'+esc(x.sku)+' · '+esc(x.item_name)+'</option>');
$('gwClassifiedLocation').innerHTML=loc;$('gwReceiptLocation').innerHTML=loc;
table('gwLocations',['Código','Localização','Unidade','Tipo','Estado'],state.locations.map(x=>'<tr><td>'+esc(x.location_code)+'</td><td>'+esc(x.location_name)+'</td><td>'+esc(state.facilities.find(f=>f.id===x.facility_id)?.name||'—')+'</td><td>'+esc(x.location_type)+'</td><td>'+ (x.is_active?'Activo':'Inactivo')+'</td></tr>'),'Não existem armazéns configurados.');
const orderLines=state.orderItems.filter(x=>['issued','partially_received'].includes(state.ordersById?.[x.order_id]?.status));
$('gwOrderItem').innerHTML=options(orderLines,'Seleccione linha de encomenda',x=>'<option value="'+esc(x.id)+'">'+esc(x.item_description)+' · '+esc(x.destination_domain||'service')+'</option>');
table('gwOrderItems',['Encomenda','Artigo','Quantidade','Destino','Artigo stock'],orderLines.map(x=>'<tr><td>'+esc(state.ordersById?.[x.order_id]?.order_number||'—')+'</td><td>'+esc(x.item_description)+'</td><td>'+fmt(x.quantity_ordered)+'</td><td>'+esc(x.destination_domain||'service')+'</td><td>'+esc(state.items.find(i=>i.id===x.general_stock_item_id)?.item_name||'—')+'</td></tr>'),'Não existem linhas de encomenda pendentes.');
const receiptLines=state.receiptItems.filter(x=>x.condition==='good'&&state.receiptsById?.[x.receipt_id]?.status==='confirmed'&&state.orderItemsById?.[x.order_item_id]?.destination_domain==='general_stock'&&!state.movements.some(m=>m.source_type==='procurement_receipt_item'&&m.source_line_id===x.id));
$('gwReceiptItem').innerHTML=options(receiptLines,'Seleccione linha recebida',x=>'<option value="'+esc(x.id)+'">'+esc(state.orderItemsById?.[x.order_item_id]?.item_description||'Artigo')+' · '+fmt(x.quantity_received)+' · '+esc(state.receiptsById?.[x.receipt_id]?.receipt_number||'')+'</option>');
const externalDomains={pharmacy:'Farmácia',diagnostics:'Diagnóstico',asset:'Património',service:'Serviço'};
const externalLines=state.receiptItems.filter(x=>state.receiptsById?.[x.receipt_id]?.status==='confirmed'&&externalDomains[state.orderItemsById?.[x.order_item_id]?.destination_domain]);
const grouped=Object.entries(externalDomains).map(([domain,label])=>({domain,label,rows:externalLines.filter(x=>state.orderItemsById?.[x.order_item_id]?.destination_domain===domain)}));
$('gwExternalReceiptSummary').innerHTML=grouped.map(x=>A.stat(x.label,x.rows.length,'Linhas confirmadas')).join('');
table('gwExternalReceiptQueue',['Recepção','Encomenda','Artigo','Destino','Condição','Quantidade','Estado da reconciliação'],externalLines.map(x=>{
 const line=state.orderItemsById?.[x.order_item_id],receipt=state.receiptsById?.[x.receipt_id],domain=line?.destination_domain||'service';
 const condition=x.condition==='good'?'Conforme':(x.condition||'Por avaliar');
 const reconciliation=x.condition==='good'?'Pendente de confirmação no módulo de destino':'Bloqueado — não conforme / requer análise';
 return '<tr><td>'+esc(receipt?.receipt_number||'—')+'</td><td>'+esc(state.ordersById?.[line?.order_id]?.order_number||line?.order_id||'—')+'</td><td>'+esc(line?.item_description||'Artigo')+'</td><td>'+esc(externalDomains[domain]||domain)+'</td><td>'+esc(condition)+'</td><td>'+fmt(x.quantity_received)+'</td><td>'+esc(reconciliation)+'</td></tr>';
}),'Não existem recepções confirmadas encaminhadas para outros módulos.');

table('gwRequisitions',['Número','Serviço','Finalidade','Estado','Prioridade','Acções'],state.requisitions.map(r=>{const lines=state.requisitionItems.filter(x=>x.requisition_id===r.id);let a=r.status==='submitted'?'<button class="btn btn-outline" data-gw-req-approve="'+esc(r.id)+'">Aprovar</button> <button class="btn btn-outline" data-gw-req-reject="'+esc(r.id)+'">Rejeitar</button>':(r.status==='approved'||r.status==='partially_fulfilled')?lines.map(x=>'<button class="btn btn-outline" data-gw-issue="'+esc(x.id)+'">Entregar '+esc(state.items.find(i=>i.id===x.item_id)?.item_name||'artigo')+'</button>').join(' '):'—';a+=' '+documentActions('requisition',r.id);return '<tr><td>'+esc(r.request_number)+'</td><td>'+esc(state.departments.find(d=>d.id===r.department_id)?.name||'—')+'</td><td>'+esc(r.purpose)+'</td><td>'+esc(r.status)+'</td><td>'+esc(r.priority)+'</td><td>'+a+'</td></tr>';}),'Ainda não existem requisições.');
table('gwTransfers',['Número','Origem','Destino','Estado','Acções'],state.transfers.map(t=>{let a='—';if(t.status==='draft')a='<button class="btn btn-outline" data-gw-transfer-submit="'+esc(t.id)+'">Submeter</button>';if(t.status==='submitted')a='<button class="btn btn-outline" data-gw-transfer-approve="'+esc(t.id)+'">Aprovar</button> <button class="btn btn-outline" data-gw-transfer-reject="'+esc(t.id)+'">Rejeitar</button>';if(t.status==='approved')a='<button class="btn btn-outline" data-gw-transfer-dispatch="'+esc(t.id)+'">Expedir</button>';if(t.status==='dispatched')a='<button class="btn btn-outline" data-gw-transfer-receive="'+esc(t.id)+'">Confirmar recepção</button>';if(['dispatched','received'].includes(t.status))a+=' '+documentActions('transfer',t.id);return '<tr><td>'+esc(t.transfer_number)+'</td><td>'+esc(state.locations.find(l=>l.id===t.source_location_id)?.location_name||'—')+'</td><td>'+esc(state.locations.find(l=>l.id===t.destination_location_id)?.location_name||'—')+'</td><td>'+esc(t.status)+'</td><td>'+a+'</td></tr>';}),'Ainda não existem transferências.');

table('gwCounts',['Inventário','Armazém','Estado','Linhas','Divergências','Acções'],state.counts.map(x=>{const rows=state.countItems.filter(i=>i.count_id===x.id);const variances=rows.filter(i=>i.counted_quantity!==null&&Number(i.variance_quantity)!==0).length;let actions=x.status==='draft'?'<button class="btn btn-outline" data-gw-count-submit="'+esc(x.id)+'">Submeter contagem</button>':x.status==='submitted'?'<button class="btn btn-outline" data-gw-count-approve="'+esc(x.id)+'">Aprovar</button> <button class="btn btn-outline" data-gw-count-reject="'+esc(x.id)+'">Rejeitar</button>':x.status==='approved'?'<button class="btn btn-outline" data-gw-count-post="'+esc(x.id)+'">Aplicar ajustes</button>':'—';actions+=' '+documentActions('count',x.id);if(x.status==='posted')actions+=' '+documentActions('adjustment',x.id);return '<tr><td>'+esc(x.count_number)+'</td><td>'+esc(state.locations.find(l=>l.id===x.location_id)?.location_name||'—')+'</td><td>'+esc(x.status)+'</td><td>'+rows.length+'</td><td>'+variances+'</td><td>'+actions+'</td></tr>';}),'Ainda não existem inventários.');
table('gwCountLines',['Inventário','Artigo','Lote','Saldo de referência','Contagem física','Diferença','Acção'],state.countItems.filter(x=>state.counts.find(y=>y.id===x.count_id)?.status==='draft').map(x=>'<tr><td>'+esc(state.counts.find(y=>y.id===x.count_id)?.count_number||'—')+'</td><td>'+esc(state.items.find(i=>i.id===x.item_id)?.item_name||'—')+'</td><td>'+esc(state.lots.find(l=>l.id===x.lot_id)?.lot_number||'—')+'</td><td>'+fmt(x.expected_quantity)+'</td><td>'+(x.counted_quantity===null?'<span class="muted">Por contar</span>':fmt(x.counted_quantity))+'</td><td>'+(x.counted_quantity===null?'—':fmt(x.variance_quantity))+'</td><td><button class="btn btn-outline" data-gw-count-line="'+esc(x.id)+'">Registar contagem</button></td></tr>'),'Não existem linhas de inventário em aberto.');
const today=new Date();const soon=new Date();soon.setDate(today.getDate()+60);const alerts=[];
for(const item of state.items){const available=state.lots.filter(l=>l.item_id===item.id).reduce((a,l)=>a+Math.max(0,Number(l.quantity_on_hand)-Number(l.quantity_reserved)-Number(l.quantity_quarantine)),0);if(Number(item.minimum_stock)>0&&available<=Number(item.minimum_stock))alerts.push('<tr><td>'+esc(item.item_name)+'</td><td>Stock mínimo</td><td>'+fmt(available)+' / mínimo '+fmt(item.minimum_stock)+'</td></tr>');}
for(const lot of state.lots){if(lot.expiry_date){const d=new Date(lot.expiry_date+'T00:00:00');if(d<=soon)alerts.push('<tr><td>'+esc(state.items.find(i=>i.id===lot.item_id)?.item_name||'Artigo')+' · '+esc(lot.lot_number||'Sem lote')+'</td><td>'+(d<today?'Expirado':'Validade até 60 dias')+'</td><td>'+esc(lot.expiry_date)+' · '+fmt(lot.quantity_on_hand)+'</td></tr>');}if(Number(lot.quantity_quarantine)>0)alerts.push('<tr><td>'+esc(state.items.find(i=>i.id===lot.item_id)?.item_name||'Artigo')+' · '+esc(lot.lot_number||'Sem lote')+'</td><td>Quarentena</td><td>'+fmt(lot.quantity_quarantine)+'</td></tr>');}
table('gwStockAlerts',['Artigo / lote','Alerta','Detalhe'],alerts,'Sem alertas de stock mínimo, validade ou quarentena.');
const lots=state.lots.map(l=>({...l,item:state.items.find(i=>i.id===l.item_id),location:state.locations.find(z=>z.id===l.location_id)}));
table('gwStockList',['SKU','Artigo','Localização','Lote','Validade','Quantidade','Reservado','Disponível','Estado','Acções'],lots.map(x=>'<tr><td>'+esc(x.item?.sku||'—')+'</td><td>'+esc(x.item?.item_name||'—')+'</td><td>'+esc(x.location?.location_name||'—')+'</td><td>'+esc(x.lot_number||'—')+'</td><td>'+esc(x.expiry_date||'—')+'</td><td>'+fmt(x.quantity_on_hand)+'</td><td>'+fmt(x.quantity_reserved)+'</td><td>'+fmt(Number(x.quantity_on_hand)-Number(x.quantity_reserved)-Number(x.quantity_quarantine))+'</td><td>'+esc(x.status)+'</td><td><button class="btn btn-outline" data-gw-quarantine="'+esc(x.id)+'">Quarentena</button> <button class="btn btn-outline" data-gw-release="'+esc(x.id)+'">Libertar</button> <button class="btn btn-outline" data-gw-return="'+esc(x.id)+'">Devolução</button></td></tr>'),'Sem saldo registado. O stock só aparece após recepção confirmada.');
table('gwMovements',['Data','Artigo','Tipo','Quantidade','Motivo','Actor','Documento'],state.movements.slice(0,100).map(x=>{const supported=['receipt','issue','return','quarantine','release_quarantine','adjustment_in','adjustment_out'].includes(x.movement_type);return '<tr><td>'+esc(new Date(x.occurred_at).toLocaleString('pt-AO'))+'</td><td>'+esc(state.items.find(i=>i.id===x.item_id)?.item_name||'—')+'</td><td>'+esc(x.movement_type)+'</td><td>'+fmt(x.quantity_delta)+'</td><td>'+esc(x.reason||'—')+'</td><td>'+esc(x.actor_user_id?'Utilizador registado':'—')+'</td><td>'+(supported?documentActions('movement',x.id):'Ver guia de transferência')+'</td></tr>';}),'Ainda não existem movimentos.');
}
async function load(){
const [cats,items,locs,lots,movs,fac,dep,orders,orderItems,receipts,receiptItems,requisitions,requisitionItems,transfers,transferItems,counts,countItems]=await Promise.all([
h().from('general_stock_categories').select('*').eq('organization_id',org()).order('category_name'),
h().from('general_stock_items').select('*').eq('organization_id',org()).order('item_name'),
h().from('general_stock_locations').select('*').eq('organization_id',org()).eq('is_active',true).order('location_name'),
h().from('general_stock_lots').select('*').eq('organization_id',org()).order('expiry_date'),
h().from('general_stock_movements').select('*').eq('organization_id',org()).order('occurred_at',{ascending:false}).limit(100),
c().from('facilities').select('id,name').eq('organization_id',org()).order('name'),
c().from('departments').select('id,name,facility_id').eq('organization_id',org()).order('name'),
h().from('procurement_orders').select('id,order_number,status').eq('organization_id',org()).limit(1000),
h().from('procurement_order_items').select('*').eq('organization_id',org()).limit(500),
h().from('procurement_receipts').select('id,receipt_number,status').eq('organization_id',org()).eq('status','confirmed'),
h().from('procurement_receipt_items').select('*').eq('organization_id',org()).limit(1000),
h().from('general_stock_requisitions').select('*').eq('organization_id',org()).order('created_at',{ascending:false}).limit(200),
h().from('general_stock_requisition_items').select('*').eq('organization_id',org()).limit(1000),
h().from('general_stock_transfers').select('*').eq('organization_id',org()).order('created_at',{ascending:false}).limit(200),
h().from('general_stock_transfer_items').select('*').eq('organization_id',org()).limit(1000),
h().from('general_stock_counts').select('*').eq('organization_id',org()).order('created_at',{ascending:false}).limit(200),
h().from('general_stock_count_items').select('*').eq('organization_id',org()).limit(2000)
]);
for(const [name,r] of Object.entries({cats,items,locs,lots,movs,fac,dep,orders,orderItems,receipts,receiptItems,requisitions,requisitionItems,transfers,transferItems,counts,countItems}))if(r.error)throw new Error(name+': '+r.error.message);
state.categories=cats.data||[];state.items=items.data||[];state.locations=locs.data||[];state.lots=lots.data||[];state.movements=movs.data||[];state.facilities=fac.data||[];state.departments=dep.data||[];state.ordersById=Object.fromEntries((orders.data||[]).map(x=>[x.id,x]));state.orderItems=orderItems.data||[];state.orderItemsById=Object.fromEntries(state.orderItems.map(x=>[x.id,x]));state.receiptsById=Object.fromEntries((receipts.data||[]).map(x=>[x.id,x]));state.receiptItems=receiptItems.data||[];state.requisitions=requisitions.data||[];state.requisitionItems=requisitionItems.data||[];state.transfers=transfers.data||[];state.transferItems=transferItems.data||[];state.counts=counts.data||[];state.countItems=countItems.data||[];renderData();
}
function bindOnce(id,event,fn){const el=$(id);if(!el||el.dataset.bound==='1')return;el.dataset.bound='1';el.addEventListener(event,e=>Promise.resolve(fn(e)).catch(err=>toast(err?.message||'Falha na operação do Armazém Geral','error')));}
function bind(){
bindOnce('gwRefresh','click',()=>load().catch(e=>toast(e.message,'error')));
bindOnce('gwStockReportPreview','click',()=>runWarehouseDocument('position',null,true));
bindOnce('gwStockReportIssue','click',()=>runWarehouseDocument('position',null,false));
for(const host of ['gwRequisitions','gwTransfers','gwCounts','gwMovements']){
 const el=$(host);if(!el||el.dataset.docBound==='1')continue;el.dataset.docBound='1';
 el.addEventListener('click',e=>{
  const b=e.target.closest('button[data-gw-doc-preview],button[data-gw-doc-issue]');if(!b)return;
  runWarehouseDocument(b.dataset.gwDocPreview||b.dataset.gwDocIssue,b.dataset.gwDocId,!!b.dataset.gwDocPreview)
   .catch(err=>toast(err?.message||'Falha na emissão documental','error'));
 });
}
bindOnce('gwCategoryForm','submit',async e=>{e.preventDefault();const {error}=await h().from('general_stock_categories').insert({organization_id:org(),category_code:val('gwCategoryCode'),category_name:val('gwCategoryName')});if(error)throw error;toast('Categoria criada.');e.target.reset();await load();});
bindOnce('gwItemForm','submit',async e=>{e.preventDefault();const {error}=await A.supabase.rpc('api_general_stock_create_item',{p_organization_id:org(),p_category_id:val('gwItemCategory'),p_sku:val('gwSku'),p_item_name:val('gwItemName'),p_unit_of_measure:val('gwUnit'),p_item_type:val('gwItemType'),p_barcode:val('gwBarcode')||null,p_manufacturer:val('gwManufacturer')||null,p_tracks_lot:$('gwTracksLot').checked,p_tracks_expiry:$('gwTracksExpiry').checked,p_minimum_stock:Number(val('gwMinimum')||0),p_reorder_quantity:Number(val('gwReorder')||0)});if(error)throw new Error(error.message);toast('Artigo criado.');e.target.reset();await load();});
bindOnce('gwLocationForm','submit',async e=>{e.preventDefault();const {error}=await A.supabase.rpc('api_general_stock_create_location',{p_organization_id:org(),p_facility_id:val('gwFacility'),p_department_id:val('gwDepartment')||null,p_location_code:val('gwLocationCode'),p_location_name:val('gwLocationName'),p_location_type:val('gwLocationType')});if(error)throw toast(error.message,'error');toast('Localização criada.');e.target.reset();await load();});
bindOnce('gwClassifyForm','submit',async e=>{e.preventDefault();const domain=val('gwDestination');const {error}=await A.supabase.rpc('api_general_stock_classify_procurement_order_item',{p_organization_id:org(),p_order_item_id:val('gwOrderItem'),p_destination_domain:domain,p_general_stock_item_id:domain==='general_stock'?val('gwClassifiedItem'):null,p_general_stock_location_id:domain==='general_stock'?val('gwClassifiedLocation')||null:null});if(error)throw toast(error.message,'error');toast('Destino da linha de compra actualizado.');await load();});
bindOnce('gwReceiptForm','submit',async e=>{e.preventDefault();const {error}=await A.supabase.rpc('api_general_stock_receive_procurement_receipt',{p_organization_id:org(),p_receipt_item_id:val('gwReceiptItem'),p_destination_location_id:val('gwReceiptLocation'),p_lot_number:val('gwLotNumber')||null,p_expiry_date:val('gwExpiry')||null,p_unit_cost:Number(val('gwUnitCost')||0)});if(error)throw toast(error.message,'error');toast('Recepção integrada no Armazém Geral.');e.target.reset();await load();});
bindOnce('gwSearch','input',()=>{const q=val('gwSearch').toLowerCase();document.querySelectorAll('#gwStockList tbody tr').forEach(tr=>tr.hidden=!tr.textContent.toLowerCase().includes(q));});

bindOnce('gwReqForm','submit',async e=>{
 e.preventDefault();
 const facility=val('gwReqFacility'),department=val('gwReqDepartment'),item=state.items.find(x=>x.id===val('gwReqItem'));
 if(!item)throw new Error('Seleccione um artigo válido.');
 const {data:rq,error}=await h().from('general_stock_requisitions').insert({organization_id:org(),facility_id:facility,department_id:department,request_number:val('gwReqNumber'),priority:val('gwReqPriority'),purpose:val('gwReqPurpose'),requested_for:val('gwReqDate')||null}).select('*').single();
 if(error)throw error;
 const {error:lineError}=await h().from('general_stock_requisition_items').insert({organization_id:org(),facility_id:facility,requisition_id:rq.id,item_id:item.id,quantity_requested:Number(val('gwReqQty')),unit_of_measure:item.unit_of_measure,notes:null});
 if(lineError)throw new Error('A requisição ficou guardada em rascunho, mas não foi possível gravar a linha: '+lineError.message);
 const {error:submitError}=await A.supabase.rpc('api_general_stock_submit_requisition',{p_organization_id:org(),p_requisition_id:rq.id});
 if(submitError)throw new Error('A requisição foi guardada, mas não foi submetida: '+submitError.message);
 toast('Requisição criada e submetida.');e.target.reset();await load();
});
bindOnce('gwTransferForm','submit',async e=>{
 e.preventDefault();
 if(val('gwTransferSource')===val('gwTransferDestination'))throw new Error('A origem e o destino têm de ser diferentes.');
 const {data,error}=await A.supabase.rpc('api_general_stock_create_transfer',{p_organization_id:org(),p_facility_id:val('gwTransferFacility'),p_transfer_number:val('gwTransferNumber'),p_source_location_id:val('gwTransferSource'),p_destination_location_id:val('gwTransferDestination'),p_reason:val('gwTransferReason'),p_lines:[{lot_id:val('gwTransferLot'),quantity:Number(val('gwTransferQty'))}]});
 if(error)throw error;
 toast('Transferência criada em rascunho. Submeta-a para aprovação.');e.target.reset();await load();
});
bindOnce('gwRequisitions','click',async e=>{
 const b=e.target.closest('button[data-gw-req-approve],button[data-gw-req-reject],button[data-gw-issue]');if(!b)return;
 if(b.dataset.gwReqApprove||b.dataset.gwReqReject){
  const id=b.dataset.gwReqApprove||b.dataset.gwReqReject,approve=!!b.dataset.gwReqApprove;
  const lines=state.requisitionItems.filter(x=>x.requisition_id===id).map(x=>({item_id:x.id,quantity_approved:approve?Number(x.quantity_requested):0}));
  const {error}=await A.supabase.rpc('api_general_stock_review_requisition',{p_organization_id:org(),p_requisition_id:id,p_decision:approve?'approve':'reject',p_lines:approve?lines:[]});
  if(error)throw error;toast(approve?'Requisição aprovada.':'Requisição rejeitada.');await load();return;
 }
 if(b.dataset.gwIssue){
  const line=state.requisitionItems.find(x=>x.id===b.dataset.gwIssue);if(!line)throw new Error('Linha de requisição não encontrada.');
  const lotOptions=state.lots.filter(l=>l.item_id===line.item_id&&l.facility_id===line.facility_id&&l.status==='available'&&Number(l.quantity_on_hand)-Number(l.quantity_reserved)-Number(l.quantity_quarantine)>0);
  if(!lotOptions.length)throw new Error('Não existe lote disponível para este artigo nesta unidade.');
  const lotId=lotOptions[0].id,remaining=Number(line.quantity_approved)-Number(line.quantity_fulfilled);
  const qty=Number(prompt('Quantidade a entregar (máximo '+remaining+'):',String(remaining)));
  if(!Number.isFinite(qty)||qty<=0||qty>remaining)throw new Error('Quantidade inválida.');
  const reason=prompt('Motivo / observação da saída:','Entrega da requisição '+state.requisitions.find(r=>r.id===line.requisition_id)?.request_number);
  if(!reason||reason.trim().length<3)throw new Error('Indique um motivo válido.');
  const {error}=await A.supabase.rpc('api_general_stock_issue',{p_organization_id:org(),p_lot_id:lotId,p_quantity:qty,p_reason:reason.trim(),p_requisition_item_id:line.id,p_idempotency_key:'gw-issue-'+crypto.randomUUID()});
  if(error)throw error;toast('Saída registada e associada à requisição.');await load();
 }
});
bindOnce('gwTransfers','click',async e=>{
 const b=e.target.closest('button[data-gw-transfer-submit],button[data-gw-transfer-approve],button[data-gw-transfer-reject],button[data-gw-transfer-dispatch],button[data-gw-transfer-receive]');if(!b)return;
 const id=b.dataset.gwTransferSubmit||b.dataset.gwTransferApprove||b.dataset.gwTransferReject||b.dataset.gwTransferDispatch||b.dataset.gwTransferReceive;
 let action,args={p_organization_id:org(),p_transfer_id:id};
 if(b.dataset.gwTransferSubmit)action='api_general_stock_submit_transfer';
 else if(b.dataset.gwTransferApprove||b.dataset.gwTransferReject){action='api_general_stock_review_transfer';args.p_decision=b.dataset.gwTransferApprove?'approve':'reject';}
 else if(b.dataset.gwTransferDispatch){action='api_general_stock_dispatch_transfer';args.p_idempotency_key='gw-dispatch-'+crypto.randomUUID();}
 else {action='api_general_stock_receive_transfer';args.p_idempotency_key='gw-receive-'+crypto.randomUUID();}
 const {error}=await A.supabase.rpc(action,args);if(error)throw error;toast('Operação de transferência concluída.');await load();
});

bindOnce('gwCountForm','submit',async e=>{
 e.preventDefault();const {error}=await A.supabase.rpc('api_general_stock_create_count',{p_organization_id:org(),p_facility_id:val('gwCountFacility'),p_location_id:val('gwCountLocation'),p_count_number:val('gwCountNumber'),p_notes:val('gwCountNotes')||null});
 if(error)throw error;toast('Inventário aberto. Registe a contagem física de cada lote.');e.target.reset();await load();
});
bindOnce('gwCountLines','click',async e=>{
 const b=e.target.closest('button[data-gw-count-line]');if(!b)return;const line=state.countItems.find(x=>x.id===b.dataset.gwCountLine);if(!line)return;
 const raw=prompt('Quantidade física contada:',line.counted_quantity===null?String(line.expected_quantity):String(line.counted_quantity));if(raw===null)return;
 const qty=Number(raw);if(!Number.isFinite(qty)||qty<0)throw new Error('Quantidade contada inválida.');
 const note=prompt('Observação da contagem (opcional):','');
 const {error}=await A.supabase.rpc('api_general_stock_record_count_line',{p_organization_id:org(),p_count_item_id:line.id,p_counted_quantity:qty,p_notes:note||null});
 if(error)throw error;toast('Contagem registada.');await load();
});
bindOnce('gwCounts','click',async e=>{
 const b=e.target.closest('button[data-gw-count-submit],button[data-gw-count-approve],button[data-gw-count-reject],button[data-gw-count-post]');if(!b)return;
 const id=b.dataset.gwCountSubmit||b.dataset.gwCountApprove||b.dataset.gwCountReject||b.dataset.gwCountPost;
 if(b.dataset.gwCountSubmit){const {error}=await A.supabase.rpc('api_general_stock_submit_count',{p_organization_id:org(),p_count_id:id});if(error)throw error;toast('Inventário submetido para revisão.');}
 else if(b.dataset.gwCountApprove||b.dataset.gwCountReject){const approve=!!b.dataset.gwCountApprove;const note=prompt('Observação da revisão (opcional):','');const {error}=await A.supabase.rpc('api_general_stock_review_count',{p_organization_id:org(),p_count_id:id,p_decision:approve?'approve':'reject',p_review_notes:note||null});if(error)throw error;toast(approve?'Inventário aprovado.':'Inventário rejeitado.');}
 else {if(!confirm('Aplicar os ajustes aprovados ao stock? Esta operação altera os saldos e cria movimentos de auditoria.'))return;const {error}=await A.supabase.rpc('api_general_stock_post_count',{p_organization_id:org(),p_count_id:id});if(error)throw error;toast('Ajustes aplicados e movimentos registados.');}
 await load();
});


bindOnce('gwStockList','click',async e=>{
 const b=e.target.closest('button[data-gw-quarantine],button[data-gw-release],button[data-gw-return]');if(!b)return;
 const lotId=b.dataset.gwQuarantine||b.dataset.gwRelease||b.dataset.gwReturn;
 const lot=state.lots.find(x=>x.id===lotId);if(!lot)return;
 const isReturn=!!b.dataset.gwReturn,release=!!b.dataset.gwRelease;
 let sourceMovementId=null,max;
 if(isReturn){
  const {data:issues,error:issueError}=await h().from('general_stock_movements').select('*').eq('organization_id',org()).eq('lot_id',lot.id).eq('movement_type','issue').order('occurred_at',{ascending:false}).limit(100);
  if(issueError)throw issueError;
  const {data:returns,error:returnError}=await h().from('general_stock_movements').select('source_id,quantity_delta').eq('organization_id',org()).eq('source_type','issue_return').eq('movement_type','return');
  if(returnError)throw returnError;
  const eligible=(issues||[]).map(x=>({...x,remaining:Math.abs(Number(x.quantity_delta))-(returns||[]).filter(y=>y.source_id===x.id).reduce((a,y)=>a+Number(y.quantity_delta),0)})).filter(x=>x.remaining>0);
  if(!eligible.length)throw new Error('Não existe uma saída original com quantidade disponível para devolução neste lote.');
  const choices=eligible.map((x,i)=>(i+1)+'. '+new Date(x.occurred_at).toLocaleString('pt-AO')+' · '+fmt(Math.abs(x.quantity_delta))+' unidades · por devolver '+fmt(x.remaining)+' · '+(x.reason||'')).join('\n');
  const pick=Number(prompt('Seleccione a saída original para associar a devolução:\n'+choices,'1'));
  if(!Number.isInteger(pick)||pick<1||pick>eligible.length)throw new Error('Selecção de saída inválida.');
  sourceMovementId=eligible[pick-1].id;max=eligible[pick-1].remaining;
 } else max=release?Number(lot.quantity_quarantine):Number(lot.quantity_on_hand)-Number(lot.quantity_reserved)-Number(lot.quantity_quarantine);
 const qty=Number(prompt('Quantidade (máximo '+fmt(max)+'):',String(max)));
 if(!Number.isFinite(qty)||qty<=0||qty>max)throw new Error('Quantidade inválida.');
 const reason=prompt('Motivo obrigatório:','');if(!reason||reason.trim().length<3)throw new Error('Indique um motivo com pelo menos 3 caracteres.');
 let rpc,args;
 if(isReturn){rpc='api_general_stock_return';args={p_organization_id:org(),p_lot_id:lot.id,p_source_movement_id:sourceMovementId,p_quantity:qty,p_reason:reason.trim(),p_idempotency_key:'gw-return-'+crypto.randomUUID()};}
 else {rpc='api_general_stock_quarantine';args={p_organization_id:org(),p_lot_id:lot.id,p_quantity:qty,p_reason:reason.trim(),p_release:release,p_idempotency_key:'gw-quarantine-'+crypto.randomUUID()};}
 const {error}=await A.supabase.rpc(rpc,args);if(error)throw error;
 toast(isReturn?'Devolução associada à saída original.':release?'Quantidade libertada da quarentena.':'Quantidade colocada em quarentena.');await load();
});

}
window.NOVA_GeneralWarehouseModule={render,load,bind};
})();