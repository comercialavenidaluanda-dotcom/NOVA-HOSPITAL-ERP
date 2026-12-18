(()=> {
'use strict';
const A=window.NOVA_ERP_API;if(!A)throw new Error('NOVA ERP bridge indisponível.');
const $=A.$,esc=A.esc,toast=A.toast,org=()=>A.org(),h=()=>A.supabase.schema('hospital'),c=()=>A.supabase.schema('core');
let state={categories:[],items:[],locations:[],lots:[],facilities:[],departments:[],orderItems:[],receipts:[],requisitions:[],requisitionItems:[],transfers:[],transferItems:[],pendingIssueKeys:{},pendingTransferKeys:{}};
const fmt=v=>new Intl.NumberFormat('pt-AO',{maximumFractionDigits:3}).format(Number(v)||0);
const val=id=>($(id)?.value||'').trim();
const options=(rows,placeholder,fn)=>'<option value="">'+placeholder+'</option>'+rows.map(fn).join('');
function getPendingKey(kind,id,prefix){
 const storageKey='nova_gw_pending_'+kind+'_'+id;
 try{const old=localStorage.getItem(storageKey);if(old)return old;const key=prefix+crypto.randomUUID();localStorage.setItem(storageKey,key);return key;}
 catch(e){const bucket=kind==='issue'?state.pendingIssueKeys:state.pendingTransferKeys;return bucket[id]||(bucket[id]=prefix+crypto.randomUUID());}
}
function clearPendingKey(kind,id){
 const storageKey='nova_gw_pending_'+kind+'_'+id;
 try{localStorage.removeItem(storageKey);}catch(e){}
 const bucket=kind==='issue'?state.pendingIssueKeys:state.pendingTransferKeys;delete bucket[id];
}

function renderTransferLocations(){
 const facility=val('gwTransferFacility');
 const locations=state.locations.filter(x=>facility&&x.facility_id===facility);
 const html=options(locations,'Seleccione localização',x=>'<option value="'+esc(x.id)+'">'+esc(x.location_code)+' · '+esc(x.location_name)+'</option>');
 $('gwTransferSource').innerHTML=html;$('gwTransferDestination').innerHTML=html;
 renderTransferLots();
}
function renderTransferLots(){
 const source=val('gwTransferSource');
 const lots=state.lots.filter(x=>x.location_id===source&&x.status==='available'&&Number(x.quantity_on_hand)-Number(x.quantity_reserved)-Number(x.quantity_quarantine)>0);
 $('gwTransferLot').innerHTML=options(lots,'Seleccione lote disponível',x=>'<option value="'+esc(x.id)+'">'+esc(state.items.find(i=>i.id===x.item_id)?.item_name||'Artigo')+' · '+esc(x.lot_number||'Sem lote')+' · disponível '+fmt(Number(x.quantity_on_hand)-Number(x.quantity_reserved)-Number(x.quantity_quarantine))+'</option>');
}

function render(){
return A.pageHead('Armazém Geral','Materiais de consumo institucional, expediente, limpeza, rouparia, informática consumível e peças de manutenção. Medicamentos, reagentes e activos permanecem nos seus módulos próprios.')+
'<div class="grid" id="gwKpis"></div><div class="panel"><div class="toolbar"><button class="btn btn-outline" id="gwRefresh" type="button">Actualizar</button><span class="small muted">Stock geral · dados da instituição · AOA</span></div><div id="gwStatus" class="notice">A carregar dados do armazém…</div></div>'+
'<div class="grid"><section class="panel"><h2>Categorias</h2><form id="gwCategoryForm"><div class="field"><label>Código *</label><input id="gwCategoryCode" required maxlength="40"></div><div class="field"><label>Designação *</label><input id="gwCategoryName" required maxlength="120"></div><button class="btn btn-primary">Criar categoria</button></form><div id="gwCategoryList"></div></section>'+
'<section class="panel"><h2>Novo artigo</h2><form id="gwItemForm"><div class="form-grid"><div class="field"><label>Categoria *</label><select id="gwItemCategory" required></select></div><div class="field"><label>SKU / código interno *</label><input id="gwSku" required maxlength="60"></div><div class="field"><label>Designação *</label><input id="gwItemName" required maxlength="200"></div><div class="field"><label>Código de barras</label><input id="gwBarcode" maxlength="128"></div><div class="field"><label>Tipo</label><select id="gwItemType"><option value="consumable">Consumível</option><option value="office">Material de escritório</option><option value="it_consumable">Consumível de informática</option><option value="cleaning">Limpeza e higiene</option><option value="linen">Rouparia</option><option value="maintenance_part">Peças de manutenção</option><option value="other">Outro</option></select></div><div class="field"><label>Unidade de medida *</label><input id="gwUnit" value="un" required maxlength="30"></div><div class="field"><label>Fabricante</label><input id="gwManufacturer" maxlength="120"></div><div class="field"><label>Stock mínimo</label><input id="gwMinimum" type="number" min="0" step="0.001" value="0"></div><div class="field"><label>Quantidade de reposição</label><input id="gwReorder" type="number" min="0" step="0.001" value="0"></div></div><div class="toolbar"><label><input type="checkbox" id="gwTracksLot"> Controla lote</label><label><input type="checkbox" id="gwTracksExpiry"> Controla validade</label></div><button class="btn btn-primary">Guardar artigo</button></form></section></div>'+
'<section class="panel"><h2>Armazéns e localizações</h2><form id="gwLocationForm"><div class="form-grid"><div class="field"><label>Unidade hospitalar *</label><select id="gwFacility" required></select></div><div class="field"><label>Departamento (opcional)</label><select id="gwDepartment"></select></div><div class="field"><label>Código *</label><input id="gwLocationCode" required maxlength="40"></div><div class="field"><label>Nome *</label><input id="gwLocationName" required maxlength="160"></div><div class="field"><label>Tipo</label><select id="gwLocationType"><option value="central">Armazém central</option><option value="unit">Armazém da unidade</option><option value="department">Armazém departamental</option><option value="quarantine">Quarentena</option></select></div></div><button class="btn btn-primary">Criar localização</button></form><div id="gwLocations"></div></section>'+
'<section class="panel"><h2>Classificar linhas de encomenda</h2><p class="small muted">Nesta fase, apenas o encaminhamento para Armazém Geral está operacional. Farmácia, Diagnóstico, Património e Serviços serão activados após validação dos respectivos adaptadores.</p><div id="gwOrderItems"></div><form id="gwClassifyForm"><div class="form-grid"><div class="field"><label>Linha de encomenda *</label><select id="gwOrderItem" required></select></div><div class="field"><label>Destino *</label><select id="gwDestination"><option value="general_stock">Armazém Geral</option><option value="pharmacy" disabled>Farmácia — em integração</option><option value="diagnostics" disabled>Diagnóstico — em integração</option><option value="asset" disabled>Património — em integração</option><option value="service" disabled>Serviço — em integração</option></select></div><div class="field"><label>Artigo do Armazém Geral</label><select id="gwClassifiedItem"></select></div><div class="field"><label>Local de destino</label><select id="gwClassifiedLocation"></select></div></div><button class="btn btn-primary">Guardar classificação</button></form></section>'+
'<section class="panel"><h2>Recepção de compras para stock geral</h2><p class="small muted">Só são recebidas linhas confirmadas, classificadas para stock geral e em boas condições. A operação cria o lote e o movimento de entrada.</p><form id="gwReceiptForm"><div class="form-grid"><div class="field"><label>Linha de recepção *</label><select id="gwReceiptItem" required></select></div><div class="field"><label>Armazém de destino *</label><select id="gwReceiptLocation" required></select></div><div class="field"><label>Número do lote</label><input id="gwLotNumber" maxlength="100"></div><div class="field"><label>Validade</label><input id="gwExpiry" type="date"></div><div class="field"><label>Custo unitário (AOA)</label><input id="gwUnitCost" type="number" min="0" step="0.01" value="0"></div></div><button class="btn btn-primary">Confirmar entrada no Armazém Geral</button></form></section>'+
'<div class="grid"><section class="panel"><h2>Requisições internas</h2><p class="small muted">Pedidos dos serviços, com aprovação e entrega controlada por lote.</p><form id="gwReqForm"><div class="form-grid"><div class="field"><label>Unidade *</label><select id="gwReqFacility" required></select></div><div class="field"><label>Departamento *</label><select id="gwReqDepartment" required></select></div><div class="field"><label>Número *</label><input id="gwReqNumber" required maxlength="60"></div><div class="field"><label>Prioridade</label><select id="gwReqPriority"><option value="normal">Normal</option><option value="low">Baixa</option><option value="high">Alta</option><option value="critical">Crítica</option></select></div><div class="field"><label>Finalidade *</label><input id="gwReqPurpose" required minlength="3" maxlength="500"></div><div class="field"><label>Artigo *</label><select id="gwReqItem" required></select></div><div class="field"><label>Quantidade *</label><input id="gwReqQty" type="number" min="0.001" step="0.001" required></div><div class="field"><label>Data pretendida</label><input id="gwReqDate" type="date"></div></div><button class="btn btn-primary">Criar e submeter requisição</button></form><div id="gwRequisitions"></div></section><section class="panel"><h2>Transferências entre armazéns</h2><p class="small muted">Transferências dentro da mesma unidade. A expedição reduz o lote de origem e a recepção cria o movimento no destino.</p><form id="gwTransferForm"><div class="form-grid"><div class="field"><label>Unidade *</label><select id="gwTransferFacility" required></select></div><div class="field"><label>Número *</label><input id="gwTransferNumber" required maxlength="60"></div><div class="field"><label>Origem *</label><select id="gwTransferSource" required></select></div><div class="field"><label>Destino *</label><select id="gwTransferDestination" required></select></div><div class="field"><label>Lote de origem *</label><select id="gwTransferLot" required></select></div><div class="field"><label>Quantidade *</label><input id="gwTransferQty" type="number" min="0.001" step="0.001" required></div><div class="field"><label>Motivo *</label><input id="gwTransferReason" required minlength="3" maxlength="500"></div></div><button class="btn btn-primary">Criar transferência</button></form><div id="gwTransfers"></div></section></div>'+
'<section class="panel"><h2>Posição de stock</h2><div class="toolbar"><input id="gwSearch" type="search" placeholder="Pesquisar por SKU, artigo ou código de barras"></div><div id="gwStockList"></div></section>'+
'<section class="panel"><h2>Histórico de movimentos</h2><div id="gwMovements"></div></section>';
}
function table(host,headers,rows,empty){const el=$(host);if(!el)return;el.innerHTML=rows.length?'<div class="table-wrap"><table><thead><tr>'+headers.map(x=>'<th>'+x+'</th>').join('')+'</tr></thead><tbody>'+rows.join('')+'</tbody></table></div>':'<div class="empty">'+empty+'</div>';}
function renderData(){
const activeLots=state.lots.filter(x=>Number(x.quantity_on_hand||0)>0).length,low=state.items.filter(x=>Number(x.minimum_stock||0)>0&&state.lots.filter(l=>l.item_id===x.id).reduce((a,l)=>a+Number(l.quantity_on_hand||0),0)<=Number(x.minimum_stock||0)).length;
$('gwKpis').innerHTML=A.stat('Artigos',state.items.length,'Catálogo geral')+A.stat('Armazéns',state.locations.length,'Localizações activas')+A.stat('Lotes com saldo',activeLots,'Lotes disponíveis ou em quarentena')+A.stat('Artigos no mínimo',low,'Necessitam de reposição');
$('gwStatus').textContent='Dados carregados. Não são criados saldos iniciais automaticamente.';
$('gwCategoryList').innerHTML=state.categories.length?'<ul>'+state.categories.map(x=>'<li>'+esc(x.category_code)+' — '+esc(x.category_name)+'</li>').join('')+'</ul>':'<div class="empty">Sem categorias. Crie a primeira categoria.</div>';
$('gwItemCategory').innerHTML=options(state.categories.filter(x=>x.is_active),'Seleccione categoria',x=>'<option value="'+esc(x.id)+'">'+esc(x.category_name)+'</option>');
$('gwFacility').innerHTML=options(state.facilities,'Seleccione unidade',x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>');
$('gwReqFacility').innerHTML=options(state.facilities,'Seleccione unidade',x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>');
$('gwTransferFacility').innerHTML=options(state.facilities,'Seleccione unidade',x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>');
$('gwReqDepartment').innerHTML=options(state.departments,'Seleccione departamento',x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>');
$('gwReqItem').innerHTML=options(state.items.filter(x=>x.is_active),'Seleccione artigo',x=>'<option value="'+esc(x.id)+'">'+esc(x.sku)+' · '+esc(x.item_name)+' ('+esc(x.unit_of_measure)+')</option>');
renderTransferLocations();

$('gwDepartment').innerHTML=options(state.departments,'Sem departamento',x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>');
const loc=options(state.locations,'Seleccione localização',x=>'<option value="'+esc(x.id)+'">'+esc(x.location_code)+' · '+esc(x.location_name)+'</option>');
$('gwClassifiedItem').innerHTML=options(state.items.filter(x=>x.is_active),'Seleccione artigo',x=>'<option value="'+esc(x.id)+'">'+esc(x.sku)+' · '+esc(x.item_name)+'</option>');
$('gwClassifiedLocation').innerHTML=loc;$('gwReceiptLocation').innerHTML=loc;
table('gwLocations',['Código','Localização','Unidade','Tipo','Estado'],state.locations.map(x=>'<tr><td>'+esc(x.location_code)+'</td><td>'+esc(x.location_name)+'</td><td>'+esc(state.facilities.find(f=>f.id===x.facility_id)?.name||'—')+'</td><td>'+esc(x.location_type)+'</td><td>'+ (x.is_active?'Activo':'Inactivo')+'</td></tr>'),'Não existem armazéns configurados.');
const orderLines=state.orderItems.filter(x=>['issued','partially_received'].includes(state.ordersById?.[x.order_id]?.status));
$('gwOrderItem').innerHTML=options(orderLines,'Seleccione linha de encomenda',x=>'<option value="'+esc(x.id)+'">'+esc(x.item_description)+' · '+esc(x.destination_domain||'service')+'</option>');
table('gwOrderItems',['Encomenda','Artigo','Quantidade','Destino','Artigo stock'],orderLines.map(x=>'<tr><td>'+esc(state.ordersById?.[x.order_id]?.order_number||'—')+'</td><td>'+esc(x.item_description)+'</td><td>'+fmt(x.quantity_ordered)+'</td><td>'+esc(x.destination_domain||'service')+'</td><td>'+esc(state.items.find(i=>i.id===x.general_stock_item_id)?.item_name||'—')+'</td></tr>'),'Não existem linhas de encomenda pendentes.');
const receiptLines=state.receiptItems.filter(x=>x.condition==='good'&&state.receiptsById?.[x.receipt_id]?.status==='confirmed'&&state.orderItemsById?.[x.order_item_id]?.destination_domain==='general_stock'&&!state.movements.some(m=>m.source_type==='procurement_receipt'&&m.source_line_id===x.id));
$('gwReceiptItem').innerHTML=options(receiptLines,'Seleccione linha recebida',x=>'<option value="'+esc(x.id)+'">'+esc(state.orderItemsById?.[x.order_item_id]?.item_description||'Artigo')+' · '+fmt(x.quantity_received)+' · '+esc(state.receiptsById?.[x.receipt_id]?.receipt_number||'')+'</option>');

table('gwRequisitions',['Número','Serviço','Finalidade','Estado','Prioridade','Acções'],state.requisitions.map(r=>{const lines=state.requisitionItems.filter(x=>x.requisition_id===r.id);const a=r.status==='submitted'?'<button class="btn btn-outline" data-gw-req-approve="'+esc(r.id)+'">Aprovar</button> <button class="btn btn-outline" data-gw-req-reject="'+esc(r.id)+'">Rejeitar</button>':(r.status==='approved'||r.status==='partially_fulfilled')?lines.map(x=>'<button class="btn btn-outline" data-gw-issue="'+esc(x.id)+'">Entregar '+esc(state.items.find(i=>i.id===x.item_id)?.item_name||'artigo')+'</button>').join(' '):'—';return '<tr><td>'+esc(r.request_number)+'</td><td>'+esc(state.departments.find(d=>d.id===r.department_id)?.name||'—')+'</td><td>'+esc(r.purpose)+'</td><td>'+esc(r.status)+'</td><td>'+esc(r.priority)+'</td><td>'+a+'</td></tr>';}),'Ainda não existem requisições.');
table('gwTransfers',['Número','Origem','Destino','Estado','Acções'],state.transfers.map(t=>{let a='—';if(t.status==='draft')a='<button class="btn btn-outline" data-gw-transfer-submit="'+esc(t.id)+'">Submeter</button>';if(t.status==='submitted')a='<button class="btn btn-outline" data-gw-transfer-approve="'+esc(t.id)+'">Aprovar</button> <button class="btn btn-outline" data-gw-transfer-reject="'+esc(t.id)+'">Rejeitar</button>';if(t.status==='approved')a='<button class="btn btn-outline" data-gw-transfer-dispatch="'+esc(t.id)+'">Expedir</button>';if(t.status==='dispatched')a='<button class="btn btn-outline" data-gw-transfer-receive="'+esc(t.id)+'">Confirmar recepção</button>';return '<tr><td>'+esc(t.transfer_number)+'</td><td>'+esc(state.locations.find(l=>l.id===t.source_location_id)?.location_name||'—')+'</td><td>'+esc(state.locations.find(l=>l.id===t.destination_location_id)?.location_name||'—')+'</td><td>'+esc(t.status)+'</td><td>'+a+'</td></tr>';}),'Ainda não existem transferências.');
const lots=state.lots.map(l=>({...l,item:state.items.find(i=>i.id===l.item_id),location:state.locations.find(z=>z.id===l.location_id)}));
table('gwStockList',['SKU','Artigo','Localização','Lote','Validade','Quantidade','Reservado','Disponível','Estado'],lots.map(x=>'<tr><td>'+esc(x.item?.sku||'—')+'</td><td>'+esc(x.item?.item_name||'—')+'</td><td>'+esc(x.location?.location_name||'—')+'</td><td>'+esc(x.lot_number||'—')+'</td><td>'+esc(x.expiry_date||'—')+'</td><td>'+fmt(x.quantity_on_hand)+'</td><td>'+fmt(x.quantity_reserved)+'</td><td>'+fmt(Number(x.quantity_on_hand)-Number(x.quantity_reserved)-Number(x.quantity_quarantine))+'</td><td>'+esc(x.status)+'</td></tr>'),'Sem saldo registado. O stock só aparece após recepção confirmada.');
table('gwMovements',['Data','Artigo','Tipo','Quantidade','Motivo','Actor'],state.movements.slice(0,100).map(x=>'<tr><td>'+esc(new Date(x.occurred_at).toLocaleString('pt-AO'))+'</td><td>'+esc(state.items.find(i=>i.id===x.item_id)?.item_name||'—')+'</td><td>'+esc(x.movement_type)+'</td><td>'+fmt(x.quantity_delta)+'</td><td>'+esc(x.reason||'—')+'</td><td>'+esc(x.actor_user_id?'Utilizador registado':'—')+'</td></tr>'),'Ainda não existem movimentos.');
}
async function load(){
const [cats,items,locs,lots,movs,fac,dep,orders,orderItems,receipts,receiptItems,requisitions,requisitionItems,transfers,transferItems]=await Promise.all([
h().from('general_stock_categories').select('*').eq('organization_id',org()).order('category_name'),
h().from('general_stock_items').select('*').eq('organization_id',org()).order('item_name'),
h().from('general_stock_locations').select('*').eq('organization_id',org()).eq('is_active',true).order('location_name'),
h().from('general_stock_lots').select('*').eq('organization_id',org()).order('expiry_date'),
h().from('general_stock_movements').select('*').eq('organization_id',org()).order('occurred_at',{ascending:false}).limit(100),
c().from('facilities').select('id,name').eq('organization_id',org()).order('name'),
c().from('departments').select('id,name,facility_id').eq('organization_id',org()).order('name'),
h().from('procurement_orders').select('id,order_number,status').eq('organization_id',org()).in('status',['issued','partially_received']),
h().from('procurement_order_items').select('*').eq('organization_id',org()).limit(500),
h().from('procurement_receipts').select('id,receipt_number,status').eq('organization_id',org()).eq('status','confirmed'),
h().from('procurement_receipt_items').select('*').eq('organization_id',org()).limit(1000),
h().from('general_stock_requisitions').select('*').eq('organization_id',org()).order('created_at',{ascending:false}).limit(200),
h().from('general_stock_requisition_items').select('*').eq('organization_id',org()).limit(1000),
h().from('general_stock_transfers').select('*').eq('organization_id',org()).order('created_at',{ascending:false}).limit(200),
h().from('general_stock_transfer_items').select('*').eq('organization_id',org()).limit(1000)
]);
for(const [name,r] of Object.entries({cats,items,locs,lots,movs,fac,dep,orders,orderItems,receipts,receiptItems,requisitions,requisitionItems,transfers,transferItems}))if(r.error)throw new Error(name+': '+r.error.message);
state.categories=cats.data||[];state.items=items.data||[];state.locations=locs.data||[];state.lots=lots.data||[];state.movements=movs.data||[];state.facilities=fac.data||[];state.departments=dep.data||[];state.ordersById=Object.fromEntries((orders.data||[]).map(x=>[x.id,x]));state.orderItems=orderItems.data||[];state.orderItemsById=Object.fromEntries(state.orderItems.map(x=>[x.id,x]));state.receiptsById=Object.fromEntries((receipts.data||[]).map(x=>[x.id,x]));state.receiptItems=receiptItems.data||[];state.requisitions=requisitions.data||[];state.requisitionItems=requisitionItems.data||[];state.transfers=transfers.data||[];state.transferItems=transferItems.data||[];renderData();
}
function bindOnce(id,event,fn){const el=$(id);if(!el||el.dataset.bound==='1')return;el.dataset.bound='1';el.addEventListener(event,e=>Promise.resolve(fn(e)).catch(err=>toast(err?.message||'Falha na operação do Armazém Geral','error')));}
function bind(){
bindOnce('gwRefresh','click',()=>load().catch(e=>toast(e.message,'error')));
bindOnce('gwCategoryForm','submit',async e=>{e.preventDefault();const {error}=await h().from('general_stock_categories').insert({organization_id:org(),category_code:val('gwCategoryCode'),category_name:val('gwCategoryName')});if(error)throw error;toast('Categoria criada.');e.target.reset();await load();});
bindOnce('gwItemForm','submit',async e=>{e.preventDefault();const {error}=await A.supabase.rpc('api_general_stock_create_item',{p_organization_id:org(),p_category_id:val('gwItemCategory'),p_sku:val('gwSku'),p_item_name:val('gwItemName'),p_unit_of_measure:val('gwUnit'),p_item_type:val('gwItemType'),p_barcode:val('gwBarcode')||null,p_manufacturer:val('gwManufacturer')||null,p_tracks_lot:$('gwTracksLot').checked,p_tracks_expiry:$('gwTracksExpiry').checked,p_minimum_stock:Number(val('gwMinimum')||0),p_reorder_quantity:Number(val('gwReorder')||0)});if(error)throw new Error(error.message);toast('Artigo criado.');e.target.reset();await load();});
bindOnce('gwLocationForm','submit',async e=>{e.preventDefault();const {error}=await A.supabase.rpc('api_general_stock_create_location',{p_organization_id:org(),p_facility_id:val('gwFacility'),p_department_id:val('gwDepartment')||null,p_location_code:val('gwLocationCode'),p_location_name:val('gwLocationName'),p_location_type:val('gwLocationType')});if(error)throw toast(error.message,'error');toast('Localização criada.');e.target.reset();await load();});
bindOnce('gwClassifyForm','submit',async e=>{e.preventDefault();const domain=val('gwDestination');const {error}=await A.supabase.rpc('api_general_stock_classify_procurement_order_item',{p_organization_id:org(),p_order_item_id:val('gwOrderItem'),p_destination_domain:domain,p_general_stock_item_id:domain==='general_stock'?val('gwClassifiedItem'):null,p_general_stock_location_id:domain==='general_stock'?val('gwClassifiedLocation')||null:null});if(error)throw toast(error.message,'error');toast('Destino da linha de compra actualizado.');await load();});
bindOnce('gwReceiptForm','submit',async e=>{e.preventDefault();const receiptItemId=val('gwReceiptItem');const {data:result,error}=await A.supabase.rpc('api_general_stock_receive_procurement_receipt',{p_organization_id:org(),p_receipt_item_id:receiptItemId,p_destination_location_id:val('gwReceiptLocation'),p_lot_number:val('gwLotNumber')||null,p_expiry_date:val('gwExpiry')||null,p_unit_cost:Number(val('gwUnitCost')||0),p_idempotency_key:'receipt:'+receiptItemId});if(error)throw error;toast(result?.status==='already_processed'?'Esta linha já estava integrada no Armazém Geral.':'Recepção integrada no Armazém Geral.');e.target.reset();await load();});
bindOnce('gwSearch','input',()=>{const q=val('gwSearch').toLowerCase();document.querySelectorAll('#gwStockList tbody tr').forEach(tr=>tr.hidden=!tr.textContent.toLowerCase().includes(q));});
bindOnce('gwTransferFacility','change',renderTransferLocations);
bindOnce('gwTransferSource','change',renderTransferLots);

bindOnce('gwReqForm','submit',async e=>{
 e.preventDefault();
 const facility=val('gwReqFacility'),department=val('gwReqDepartment'),item=state.items.find(x=>x.id===val('gwReqItem'));
 if(!item)throw new Error('Seleccione um artigo válido.');
 const qty=Number(val('gwReqQty'));
 if(!Number.isFinite(qty)||qty<=0)throw new Error('Indique uma quantidade válida.');
 const {data:req,error}=await A.supabase.rpc('api_general_stock_create_requisition',{
  p_organization_id:org(),p_facility_id:facility,p_department_id:department,
  p_request_number:val('gwReqNumber'),p_priority:val('gwReqPriority'),
  p_purpose:val('gwReqPurpose'),p_item_id:item.id,p_quantity:qty,
  p_requested_for:val('gwReqDate')||null,p_notes:null
 });
 if(error)throw error;
 toast(req?.status==='already_processed'?'Esta requisição já estava submetida.':'Requisição criada e submetida.');
 e.target.reset();await load();
});
bindOnce('gwTransferForm','submit',async e=>{
 e.preventDefault();
 if(val('gwTransferSource')===val('gwTransferDestination'))throw new Error('A origem e o destino têm de ser diferentes.');
 const {data,error}=await A.supabase.rpc('api_general_stock_create_transfer',{p_organization_id:org(),p_facility_id:val('gwTransferFacility'),p_transfer_number:val('gwTransferNumber'),p_source_location_id:val('gwTransferSource'),p_destination_location_id:val('gwTransferDestination'),p_reason:val('gwTransferReason'),p_lines:[{lot_id:val('gwTransferLot'),quantity:Number(val('gwTransferQty'))}]});
 if(error)throw error;
 toast(data?.status==='already_processed'?'Esta transferência já estava criada. Estado: '+(data.transfer_status||'registada')+'.':'Transferência criada em rascunho. Submeta-a para aprovação.');e.target.reset();await load();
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
  const key=getPendingKey('issue',line.id,'gw-issue-');
  const {data:issue,error}=await A.supabase.rpc('api_general_stock_issue',{p_organization_id:org(),p_lot_id:lotId,p_quantity:qty,p_reason:reason.trim(),p_requisition_item_id:line.id,p_idempotency_key:key});
  if(error){if(error.code&&!/idempot|chave/i.test(error.message||''))clearPendingKey('issue',line.id);throw error;}clearPendingKey('issue',line.id);toast(issue?.status==='already_processed'?'Esta saída já estava registada.':'Saída registada e associada à requisição.');await load();
 }
});
bindOnce('gwTransfers','click',async e=>{
 const b=e.target.closest('button[data-gw-transfer-submit],button[data-gw-transfer-approve],button[data-gw-transfer-reject],button[data-gw-transfer-dispatch],button[data-gw-transfer-receive]');if(!b)return;
 const id=b.dataset.gwTransferSubmit||b.dataset.gwTransferApprove||b.dataset.gwTransferReject||b.dataset.gwTransferDispatch||b.dataset.gwTransferReceive;
 let action,args={p_organization_id:org(),p_transfer_id:id};
 if(b.dataset.gwTransferSubmit)action='api_general_stock_submit_transfer';
 else if(b.dataset.gwTransferApprove||b.dataset.gwTransferReject){action='api_general_stock_review_transfer';args.p_decision=b.dataset.gwTransferApprove?'approve':'reject';}
 else if(b.dataset.gwTransferDispatch){action='api_general_stock_dispatch_transfer';const key=id+':dispatch';args.p_idempotency_key=getPendingKey('transfer',key,'gw-dispatch-');}
 else {action='api_general_stock_receive_transfer';const key=id+':receive';args.p_idempotency_key=getPendingKey('transfer',key,'gw-receive-');}
 const keyName=id+':'+(b.dataset.gwTransferDispatch?'dispatch':'receive');
 const {data:result,error}=await A.supabase.rpc(action,args);if(error){if(args.p_idempotency_key&&error.code&&!/idempot|chave/i.test(error.message||''))clearPendingKey('transfer',keyName);throw error;}if(args.p_idempotency_key)clearPendingKey('transfer',keyName);toast(result?.status==='already_processed'?'Esta operação já estava registada.':'Operação de transferência concluída.');await load();
});
}
window.NOVA_GeneralWarehouseModule={render,load,bind};
})();