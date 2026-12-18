(()=>{
'use strict';
const A=window.NOVA_ERP_API;
if(!A)throw new Error('NOVA ERP bridge indisponível.');
const $=A.$,esc=A.esc,toast=A.toast,org=()=>A.org(),db=()=>A.supabase.schema('hospital');
let state={assets:[],facilities:[],departments:[],selected:null};
const val=id=>($(id)?.value||'').trim();
const fmt=v=>v==null||v===''?'—':new Intl.NumberFormat('pt-AO',{maximumFractionDigits:2}).format(Number(v));
const date=v=>v?new Date(v).toLocaleDateString('pt-AO'):'—';
const nice=v=>String(v||'').replaceAll('_',' ');
const options=(rows,empty,fn)=>'<option value="">'+empty+'</option>'+rows.map(fn).join('');
function render(){
return A.pageHead('Gestão do Património','Cadastro, localização, afectação, estado de conservação e ciclo de vida dos bens da instituição.')+
'<div class="grid" id="assetKpis">'+A.stat('Bens registados','—','Património')+A.stat('Em utilização','—','Activos')+A.stat('Em manutenção','—','Intervenções')+A.stat('Fora de serviço','—','Atenção')+'</div>'+
'<div class="panel"><div class="panel-head"><div><h2>Registar bem patrimonial</h2><p class="small muted">Registe equipamentos, mobiliário, instalações técnicas, viaturas e outros activos não consumíveis. O inventário clínico especializado mantém a sua referência de origem.</p></div></div>'+
'<form id="assetForm"><div class="form-grid">'+
'<div class="field"><label>Código patrimonial *</label><input id="asCode" required maxlength="60" placeholder="PAT-000001"></div>'+
'<div class="field"><label>Designação do bem *</label><input id="asName" required maxlength="180"></div>'+
'<div class="field"><label>Categoria *</label><select id="asCategory" required><option value="">Seleccione</option><option value="medical_equipment">Equipamento médico</option><option value="it_equipment">Informática</option><option value="furniture">Mobiliário</option><option value="building_infrastructure">Instalações e infra-estruturas</option><option value="vehicle">Viaturas</option><option value="power_equipment">Energia e geradores</option><option value="other">Outro</option></select></div>'+
'<div class="field"><label>Subcategoria</label><input id="asSubcategory" maxlength="100"></div>'+
'<div class="field"><label>Unidade *</label><select id="asFacility" required></select></div>'+
'<div class="field"><label>Departamento</label><select id="asDepartment"></select></div>'+
'<div class="field"><label>Marca</label><input id="asBrand" maxlength="100"></div>'+
'<div class="field"><label>Modelo</label><input id="asModel" maxlength="100"></div>'+
'<div class="field"><label>Número de série</label><input id="asSerial" maxlength="120"></div>'+
'<div class="field"><label>Código de barras</label><input id="asBarcode" maxlength="120"></div>'+
'<div class="field"><label>Data de aquisição</label><input id="asAcquired" type="date"></div>'+
'<div class="field"><label>Fornecedor</label><input id="asSupplier" maxlength="180"></div>'+
'<div class="field"><label>Valor de aquisição</label><input id="asCost" type="number" min="0" step="0.01"></div>'+
'<div class="field"><label>Moeda</label><select id="asCurrency"><option value="AOA">AOA — Kwanza</option><option value="USD">USD — Dólar</option><option value="EUR">EUR — Euro</option></select></div>'+
'<div class="field"><label>Vida útil (meses)</label><input id="asLife" type="number" min="1" step="1"></div>'+
'<div class="field"><label>Valor residual</label><input id="asResidual" type="number" min="0" step="0.01" value="0"></div>'+
'<div class="field"><label>Fim da garantia</label><input id="asWarranty" type="date"></div>'+
'<div class="field"><label>Estado de conservação</label><select id="asCondition"><option value="new">Novo</option><option value="good" selected>Bom</option><option value="fair">Razoável</option><option value="poor">Mau</option><option value="out_of_service">Fora de serviço</option></select></div>'+
'<div class="field wide"><label>Localização exacta</label><input id="asLocation" maxlength="180" placeholder="Edifício, piso, sala, armazém…"></div>'+
'<div class="field wide"><label>Descrição / observações</label><textarea id="asDescription" rows="2" maxlength="3000"></textarea></div>'+
'</div><div class="toolbar"><button class="btn btn-primary" type="submit">Guardar bem patrimonial</button><button class="btn btn-outline" type="reset" id="asReset">Limpar formulário</button></div></form></div>'+
'<div class="panel"><div class="panel-head"><div><h2>Inventário patrimonial</h2><p class="small muted">Pesquisa por código, designação, número de série ou código de barras.</p></div><button class="btn btn-outline" id="asRefresh" type="button">Actualizar</button></div>'+
'<div class="toolbar"><input id="asSearch" placeholder="Pesquisar bem patrimonial…" style="min-width:240px"><select id="asStatus"><option value="">Todos os estados</option><option value="active">Em utilização</option><option value="in_maintenance">Em manutenção</option><option value="inactive">Inactivo</option><option value="disposed">Alienado</option><option value="written_off">Abatido</option></select></div>'+
'<div id="assetList"><div class="empty">A carregar inventário…</div></div></div>'+
'<div class="panel" id="assetDetail"><div class="empty">Seleccione um bem para consultar afectações e histórico.</div></div>';
}
function fillOptions(){
const fac=options(state.facilities,'Seleccione a unidade',x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>');
if($('asFacility'))$('asFacility').innerHTML=fac;
const fill=()=>{const f=$('asFacility')?.value;const rows=state.departments.filter(x=>!f||x.facility_id===f);$('asDepartment').innerHTML=options(rows,'Sem departamento',x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>');};
if($('asFacility')&&$('asFacility').dataset.bound!=='1'){$('asFacility').dataset.bound='1';$('asFacility').addEventListener('change',fill);}
fill();
}
function renderList(){
const host=$('assetList');if(!host)return;
const q=val('asSearch').toLowerCase(),status=val('asStatus');
const rows=state.assets.filter(x=>(!status||x.operational_status===status)&&(!q||[x.asset_code,x.asset_name,x.serial_number,x.barcode,x.location_label].some(v=>String(v||'').toLowerCase().includes(q))));
host.innerHTML=rows.length?'<div class="table-wrap"><table><thead><tr><th>Código / Bem</th><th>Categoria</th><th>Unidade / Local</th><th>Estado</th><th>Valor aquisição</th><th></th></tr></thead><tbody>'+rows.map(x=>'<tr><td><b>'+esc(x.asset_code)+'</b><br>'+esc(x.asset_name)+'</td><td>'+esc(nice(x.category))+'</td><td>'+esc(state.facilities.find(f=>f.id===x.facility_id)?.name||'—')+'<br>'+esc(x.location_label||'—')+'</td><td>'+esc(nice(x.operational_status))+' · '+esc(nice(x.asset_condition))+'</td><td>'+fmt(x.acquisition_cost)+' '+esc(x.currency_code)+'</td><td><button class="btn btn-outline btn-sm" data-asset-open="'+esc(x.id)+'" type="button">Consultar</button></td></tr>').join('')+'</tbody></table></div>':'<div class="empty">Não foram encontrados bens com estes critérios.</div>';
host.querySelectorAll('[data-asset-open]').forEach(b=>b.addEventListener('click',()=>selectAsset(b.dataset.assetOpen)));
const k=$('assetKpis');if(k)k.innerHTML=A.stat('Bens registados',state.assets.length,'Património')+A.stat('Em utilização',state.assets.filter(x=>x.operational_status==='active').length,'Activos')+A.stat('Em manutenção',state.assets.filter(x=>x.operational_status==='in_maintenance').length,'Intervenções')+A.stat('Fora de serviço',state.assets.filter(x=>['inactive','disposed','written_off'].includes(x.operational_status)).length,'Atenção');
}
async function load(){
bind();
const [f,d,a]=await Promise.all([
A.supabase.schema('core').from('facilities').select('id,name').eq('organization_id',org()).order('name'),
A.supabase.schema('core').from('departments').select('id,name,facility_id').eq('organization_id',org()).order('name'),
db().from('fixed_assets').select('*').eq('organization_id',org()).order('asset_code').limit(1000)
]);
if(f.error)throw f.error;if(d.error)throw d.error;if(a.error)throw a.error;
state.facilities=f.data||[];state.departments=d.data||[];state.assets=a.data||[];
fillOptions();renderList();
}
async function submit(e){
e.preventDefault();const b=e.submitter;if(b)b.disabled=true;
try{
const cost=val('asCost'),life=val('asLife'),residual=val('asResidual');
const payload={organization_id:org(),facility_id:val('asFacility'),department_id:val('asDepartment')||null,asset_code:val('asCode'),asset_name:val('asName'),category:val('asCategory'),subcategory:val('asSubcategory')||null,brand:val('asBrand')||null,model:val('asModel')||null,serial_number:val('asSerial')||null,barcode:val('asBarcode')||null,acquisition_date:val('asAcquired')||null,acquisition_cost:cost===''?null:Number(cost),currency_code:val('asCurrency'),supplier_name:val('asSupplier')||null,useful_life_months:life===''?null:Number(life),residual_value:residual===''?0:Number(residual),warranty_end:val('asWarranty')||null,asset_condition:val('asCondition'),location_label:val('asLocation')||null,description:val('asDescription')||null,created_by:A.currentUser.id};
const {data,error}=await db().from('fixed_assets').insert(payload).select('id,asset_code,asset_name').single();if(error)throw error;
 toast('Bem patrimonial registado com sucesso. O histórico foi registado automaticamente.');
e.target.reset();$('asResidual').value='0';fillOptions();await load();await selectAsset(data.id);
}catch(err){toast(err.message||'Não foi possível guardar o bem patrimonial. Verifique as permissões.','error');}finally{if(b)b.disabled=false;}
}
async function selectAsset(id){
const host=$('assetDetail');if(!host)return;host.innerHTML='<div class="empty">A carregar ficha patrimonial…</div>';
const asset=state.assets.find(x=>x.id===id);if(!asset)return;
const [ass,ev,mr,diag]=await Promise.all([
db().from('fixed_asset_assignments').select('*').eq('organization_id',org()).eq('asset_id',id).order('assigned_at',{ascending:false}).limit(50),
db().from('fixed_asset_events').select('*').eq('organization_id',org()).eq('asset_id',id).order('occurred_at',{ascending:false}).limit(100),
db().from('maintenance_requests').select('id,request_code,title,status,priority,requested_at').eq('organization_id',org()).eq('asset_id',id).order('requested_at',{ascending:false}).limit(50),
A.supabase.schema('clinical').from('diagnostic_equipment').select('id,asset_code,name,status,calibration_due,maintenance_due').eq('organization_id',org()).eq('fixed_asset_id',id).limit(10).catch(()=>({data:[],error:null}))
]);
if(ass.error||ev.error){host.innerHTML='<div class="notice error">Não foi possível consultar a ficha completa: '+esc((ass.error||ev.error).message)+'</div>';return;}
state.selected=asset;
host.innerHTML='<div class="panel-head"><div><h2>'+esc(asset.asset_code)+' — '+esc(asset.asset_name)+'</h2><p class="small muted">'+esc(nice(asset.category))+' · '+esc(asset.location_label||'Localização não indicada')+'</p></div><span class="status">'+esc(nice(asset.operational_status))+'</span></div>'+
'<div class="grid">'+A.stat('Valor de aquisição',fmt(asset.acquisition_cost)+' '+esc(asset.currency_code),'')+A.stat('Número de série',esc(asset.serial_number||'—'),'')+A.stat('Garantia até',date(asset.warranty_end),'')+A.stat('Último inventário',date(asset.last_inventory_at),'')+'</div>'+
'<div class="toolbar"><button class="btn btn-primary" id="asAssign" type="button">Afectar a responsável</button><button class="btn btn-outline" id="asEdit" type="button">Editar / transferir</button><button class="btn btn-outline" id="asInventory" type="button">Registar inventário físico</button><button class="btn btn-outline" id="asPreviewDoc" type="button">Pré-visualizar ficha</button><button class="btn btn-outline" id="asIssueDoc" type="button">Emitir ficha PDF</button></div>'+
'<form id="asEditForm" class="form-grid hidden"><div class="field"><label>Unidade *</label><select name="facility_id" id="asEditFacility" required>'+options(state.facilities,"Seleccione a unidade",x=>'<option value="'+esc(x.id)+'" '+(x.id===asset.facility_id?'selected':'')+'>'+esc(x.name)+'</option>')+'</select></div><div class="field"><label>Departamento</label><select name="department_id" id="asEditDepartment">'+options(state.departments.filter(x=>x.facility_id===asset.facility_id),"Sem departamento",x=>'<option value="'+esc(x.id)+'" '+(x.id===asset.department_id?'selected':'')+'>'+esc(x.name)+'</option>')+'</select></div><div class="field"><label>Localização</label><input name="location_label" maxlength="180" value="'+esc(asset.location_label||'')+'"></div><div class="field"><label>Estado operacional</label><select name="operational_status"><option value="active" '+(asset.operational_status==='active'?'selected':'')+'>Em utilização</option><option value="in_maintenance" '+(asset.operational_status==='in_maintenance'?'selected':'')+'>Em manutenção</option><option value="inactive" '+(asset.operational_status==='inactive'?'selected':'')+'>Inactivo</option><option value="disposed" '+(asset.operational_status==='disposed'?'selected':'')+'>Alienado</option><option value="written_off" '+(asset.operational_status==='written_off'?'selected':'')+'>Abatido</option></select></div><div class="field"><label>Conservação</label><select name="asset_condition"><option value="new" '+(asset.asset_condition==='new'?'selected':'')+'>Novo</option><option value="good" '+(asset.asset_condition==='good'?'selected':'')+'>Bom</option><option value="fair" '+(asset.asset_condition==='fair'?'selected':'')+'>Razoável</option><option value="poor" '+(asset.asset_condition==='poor'?'selected':'')+'>Mau</option><option value="out_of_service" '+(asset.asset_condition==='out_of_service'?'selected':'')+'>Fora de serviço</option><option value="disposed" '+(asset.asset_condition==='disposed'?'selected':'')+'>Alienado</option></select></div><div class="field"><label>Número de série</label><input name="serial_number" maxlength="120" value="'+esc(asset.serial_number||'')+'"></div><div class="field"><label>Código de barras</label><input name="barcode" maxlength="120" value="'+esc(asset.barcode||'')+'"></div><div class="field"><label>Fim da garantia</label><input name="warranty_end" type="date" value="'+esc(asset.warranty_end||'')+'"></div><div class="field"><label>Data de alienação / abate</label><input name="disposal_date" type="date" value="'+esc(asset.disposal_date||'')+'"></div><div class="field wide"><label>Motivo da alienação / abate</label><textarea name="disposal_reason" rows="2" maxlength="1000">'+esc(asset.disposal_reason||'')+'</textarea></div><div class="toolbar"><button class="btn btn-primary" type="submit">Guardar alterações</button><button class="btn btn-outline" type="button" id="asEditCancel">Cancelar</button></div></form>'+
'<form id="asAssignForm" class="form-grid hidden"><div class="field"><label>Responsável *</label><input id="asAssignee" required maxlength="180"></div><div class="field"><label>Utilizador (UUID, opcional)</label><input id="asAssigneeId" maxlength="36"></div><div class="field"><label>Estado na entrega</label><select id="asAssignCondition"><option value="new">Novo</option><option value="good" selected>Bom</option><option value="fair">Razoável</option><option value="poor">Mau</option><option value="damaged">Danificado</option></select></div><div class="field wide"><label>Termos / observações</label><textarea id="asCustodyTerms" rows="2"></textarea></div><div class="toolbar"><button class="btn btn-primary" type="submit">Confirmar afectação</button></div></form>'+
'<h3>Afectações e devoluções</h3>'+(ass.data.length?'<div class="table-wrap"><table><thead><tr><th>Responsável</th><th>Departamento</th><th>Entrega</th><th>Devolução</th><th>Estado</th></tr></thead><tbody>'+ass.data.map(x=>'<tr><td>'+esc(x.assigned_to_name)+'</td><td>'+esc(state.departments.find(d=>d.id===x.department_id)?.name||'—')+'</td><td>'+esc(date(x.assigned_at))+'</td><td>'+esc(date(x.returned_at))+'</td><td>'+esc(nice(x.return_condition||x.assignment_condition))+(x.returned_at?'':' <button class="btn btn-outline btn-sm" data-asset-return="'+esc(x.id)+'">Registar devolução</button>')+'</td></tr>').join('')+'</tbody></table></div>':'<div class="empty">Sem afectações registadas.</div>')+
'<h3>Equipamento clínico associado</h3>'+(diag.data?.length?'<div class="table-wrap"><table><thead><tr><th>Código</th><th>Equipamento</th><th>Estado</th><th>Calibração</th><th>Manutenção</th></tr></thead><tbody>'+diag.data.map(x=>'<tr><td>'+esc(x.asset_code)+'</td><td>'+esc(x.name)+'</td><td>'+esc(nice(x.status))+'</td><td>'+esc(date(x.calibration_due))+'</td><td>'+esc(date(x.maintenance_due))+'</td></tr>').join('')+'</tbody></table></div>':'<div class="empty">Sem equipamento clínico especializado associado. O cadastro clínico mantém-se independente.</div>')+
'<h3>Pedidos de manutenção associados</h3>'+(mr.data?.length?'<div class="table-wrap"><table><thead><tr><th>Pedido</th><th>Assunto</th><th>Prioridade</th><th>Estado</th><th>Data</th></tr></thead><tbody>'+mr.data.map(x=>'<tr><td>'+esc(x.request_code||'—')+'</td><td>'+esc(x.title)+'</td><td>'+esc(nice(x.priority))+'</td><td>'+esc(nice(x.status))+'</td><td>'+esc(date(x.requested_at))+'</td></tr>').join('')+'</tbody></table></div>':'<div class="empty">Sem pedidos de manutenção associados.</div>')+
'<h3>Histórico patrimonial</h3>'+(ev.data.length?'<ul class="timeline">'+ev.data.map(x=>'<li><b>'+esc(nice(x.event_type))+'</b> · '+esc(date(x.occurred_at))+'<div class="small muted">'+esc(x.event_note||'')+'</div></li>').join('')+'</ul>':'<div class="empty">Sem eventos registados.</div>');
$('asAssign').addEventListener('click',()=>$('asAssignForm').classList.toggle('hidden'));
$('asAssignForm').addEventListener('submit',e=>assign(e,id));
$('asEdit').addEventListener('click',()=>$('asEditForm').classList.toggle('hidden'));
$('asEditCancel').addEventListener('click',()=>$('asEditForm').classList.add('hidden'));
$('asEditFacility').addEventListener('change',()=>{const f=$('asEditFacility').value;$('asEditDepartment').innerHTML=options(state.departments.filter(x=>x.facility_id===f),'Sem departamento',x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+'</option>');});
$('asEditForm').addEventListener('submit',e=>editAsset(e,id));
$('asInventory').addEventListener('click',()=>inventory(id));$('asPreviewDoc').addEventListener('click',()=>assetDocument(id,true));$('asIssueDoc').addEventListener('click',()=>assetDocument(id,false));
host.querySelectorAll('[data-asset-return]').forEach(b=>b.addEventListener('click',()=>returnAsset(b.dataset.assetReturn,id)));
}
async function editAsset(e,id){
e.preventDefault();const form=e.currentTarget,button=e.submitter;if(button)button.disabled=true;
try{
const fd=new FormData(form),status=String(fd.get('operational_status')||'active'),disposalDate=String(fd.get('disposal_date')||''),disposalReason=String(fd.get('disposal_reason')||'').trim();
if(['disposed','written_off'].includes(status)&&(!disposalDate||!disposalReason))throw new Error('Para alienar ou abater o bem, indique a data e o motivo.');
const payload={facility_id:String(fd.get('facility_id')),department_id:String(fd.get('department_id')||'')||null,location_label:String(fd.get('location_label')||'').trim()||null,operational_status:status,asset_condition:String(fd.get('asset_condition')),serial_number:String(fd.get('serial_number')||'').trim()||null,barcode:String(fd.get('barcode')||'').trim()||null,warranty_end:String(fd.get('warranty_end')||'')||null,disposal_date:['disposed','written_off'].includes(status)?disposalDate:null,disposal_reason:['disposed','written_off'].includes(status)?disposalReason:null,updated_at:new Date().toISOString()};
const {error}=await db().from('fixed_assets').update(payload).eq('id',id).eq('organization_id',org());if(error)throw error;
toast('Ficha patrimonial actualizada. A alteração foi registada no histórico.');await load();await selectAsset(id);
}catch(err){toast(err.message||'Não foi possível actualizar o bem.','error');}finally{if(button)button.disabled=false;}
}
async function assign(e,id){
e.preventDefault();const asset=state.selected,b=e.submitter;if(b)b.disabled=true;
try{
const payload={organization_id:org(),facility_id:asset.facility_id,asset_id:id,department_id:asset.department_id,assigned_to_name:val('asAssignee'),assigned_to_user_id:val('asAssigneeId')||null,assignment_condition:val('asAssignCondition'),custody_terms:val('asCustodyTerms')||null,created_by:A.currentUser.id};
const {data,error}=await db().from('fixed_asset_assignments').insert(payload).select('id').single();if(error)throw error;
 toast('Afectação registada e adicionada automaticamente ao histórico.');
await selectAsset(id);
}catch(err){toast(err.message||'Não foi possível registar a afectação.','error');}finally{if(b)b.disabled=false;}
}
async function returnAsset(assignmentId,id){
const asset=state.selected;const condition=prompt('Estado do bem na devolução (new, good, fair, poor, damaged):','good');if(!condition)return;
if(!['new','good','fair','poor','damaged'].includes(condition)){toast('Estado de devolução inválido.','error');return;}
const {error}=await db().from('fixed_asset_assignments').update({returned_at:new Date().toISOString(),return_condition:condition}).eq('id',assignmentId).eq('organization_id',org());
if(error){toast(error.message,'error');return;}
 toast('Devolução registada e adicionada automaticamente ao histórico.');
await selectAsset(id);
}
async function inventory(id){
const asset=state.selected;
const {error}=await db().from('fixed_assets').update({last_inventory_at:new Date().toISOString()}).eq('id',id).eq('organization_id',org());
if(error){toast(error.message,'error');return;}
 toast('Verificação física registada e adicionada automaticamente ao histórico.');
await load();await selectAsset(id);
}

async function assetDocument(id,preview){
const asset=state.assets.find(x=>x.id===id);if(!asset)return;
const dept=state.departments.find(x=>x.id===asset.department_id)?.name||'—';
const content={document_title:'Ficha de cadastro patrimonial',asset_code:asset.asset_code,asset_name:asset.asset_name,category:nice(asset.category),brand_model:[asset.brand,asset.model].filter(Boolean).join(' / ')||'—',serial_number:asset.serial_number||'—',location:[asset.location_label,dept].filter(Boolean).join(' / '),acquisition_date:asset.acquisition_date||'—',acquisition_value:asset.acquisition_cost??'—',currency:asset.currency_code,condition:nice(asset.asset_condition),operational_status:nice(asset.operational_status),supplier:asset.supplier_name||'—',warranty_end:asset.warranty_end||'—'};
const issuedAt=new Date().toISOString();
if(preview){await A.printIssuedDocument({document_code:'ASSET_REGISTER',document_number:'RASCUNHO — NÃO EMITIDO',issued_at:issuedAt,content_snapshot:{document_name:'Ficha de cadastro patrimonial',issued_at:issuedAt,template_config:{show_signature:true},paper_size:'A4',orientation:'portrait',institution:{header_title:'Pré-visualização',footer_text:'RASCUNHO — NÃO EMITIDO'},content}});return;}
const result=await A.issueDocument({p_organization_id:org(),p_document_code:'ASSET_REGISTER',p_patient_id:null,p_related_resource_type:'asset',p_related_resource_id:id,p_content:content});
await A.printIssuedDocument(result);toast('Ficha patrimonial emitida e arquivada.');
}
function bind(){
const once=(id,event,fn)=>{const el=$(id);if(el&&el.dataset.assetBound!=='1'){el.dataset.assetBound='1';el.addEventListener(event,fn);}};
once('assetForm','submit',submit);once('asRefresh','click',()=>load().catch(e=>toast(e.message,'error')));
once('asSearch','input',renderList);once('asStatus','change',renderList);
}
window.NOVA_AssetModule={render,load,bind};
})();