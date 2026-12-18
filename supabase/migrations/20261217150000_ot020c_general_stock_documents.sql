-- OT-020C: warehouse operational forms on the existing institutional document engine.
-- No new document engine, storage bucket, or stock tables are introduced.
BEGIN;

DO $$
BEGIN
 IF NOT EXISTS (SELECT 1 FROM core.permissions WHERE permission_code='inventory.general.read')
 OR NOT EXISTS (SELECT 1 FROM core.permissions WHERE permission_code='inventory.general.receipt.manage')
 OR NOT EXISTS (SELECT 1 FROM core.permissions WHERE permission_code='inventory.general.issue.manage')
 OR NOT EXISTS (SELECT 1 FROM core.permissions WHERE permission_code='inventory.general.requisition.create')
 OR NOT EXISTS (SELECT 1 FROM core.permissions WHERE permission_code='inventory.general.transfer.manage')
 OR NOT EXISTS (SELECT 1 FROM core.permissions WHERE permission_code='inventory.general.count.manage')
 OR NOT EXISTS (SELECT 1 FROM core.permissions WHERE permission_code='inventory.general.count.approve')
 OR NOT EXISTS (SELECT 1 FROM core.permissions WHERE permission_code='inventory.general.return.manage')
 OR NOT EXISTS (SELECT 1 FROM core.permissions WHERE permission_code='inventory.general.quarantine.manage') THEN
  RAISE EXCEPTION 'As permissoes OT-020A/OT-020B do Armazem Geral ainda nao estao instaladas. Aplique as migracoes anteriores primeiro.';
 END IF;
END $$;

WITH catalog(document_code,display_name,category,numbering_prefix,required_permission,fields) AS (
 VALUES
 ('GENERAL_STOCK_RECEIPT','Guia de entrada de materiais','administrative','GENT','inventory.general.receipt.manage',
  '[{"key":"movement_reference","label":"Referência do movimento","type":"text","required":true},{"key":"warehouse","label":"Armazém de destino","type":"text","required":true},{"key":"item","label":"Artigo","type":"text","required":true},{"key":"lot_number","label":"Lote","type":"text"},{"key":"quantity","label":"Quantidade recebida","type":"text","required":true},{"key":"unit_of_measure","label":"Unidade de medida","type":"text"},{"key":"expiry_date","label":"Validade","type":"date"},{"key":"source_reference","label":"Documento de origem","type":"text"}]'::jsonb),
 ('GENERAL_STOCK_ISSUE','Guia de saída de materiais','administrative','GSDA','inventory.general.issue.manage',
  '[{"key":"movement_reference","label":"Referência do movimento","type":"text","required":true},{"key":"warehouse","label":"Armazém de origem","type":"text","required":true},{"key":"item","label":"Artigo","type":"text","required":true},{"key":"lot_number","label":"Lote","type":"text"},{"key":"quantity","label":"Quantidade entregue","type":"text","required":true},{"key":"unit_of_measure","label":"Unidade de medida","type":"text"},{"key":"destination_service","label":"Serviço / destino","type":"text"},{"key":"reason","label":"Finalidade / motivo","type":"textarea","required":true}]'::jsonb),
 ('GENERAL_STOCK_REQUISITION','Requisição interna de materiais','administrative','GRIN','inventory.general.requisition.create',
  '[{"key":"request_number","label":"Número da requisição","type":"text","required":true},{"key":"requesting_department","label":"Serviço requisitante","type":"text","required":true},{"key":"priority","label":"Prioridade","type":"text","required":true},{"key":"purpose","label":"Finalidade","type":"textarea","required":true},{"key":"requested_for","label":"Data pretendida","type":"date"},{"key":"lines_text","label":"Artigos e quantidades","type":"textarea","required":true},{"key":"status","label":"Estado","type":"text","required":true}]'::jsonb),
 ('GENERAL_STOCK_TRANSFER','Guia de transferência entre armazéns','administrative','GTRA','inventory.general.transfer.manage',
  '[{"key":"transfer_number","label":"Número da transferência","type":"text","required":true},{"key":"source_warehouse","label":"Armazém de origem","type":"text","required":true},{"key":"destination_warehouse","label":"Armazém de destino","type":"text","required":true},{"key":"lines_text","label":"Artigos, lotes e quantidades","type":"textarea","required":true},{"key":"reason","label":"Motivo","type":"textarea","required":true},{"key":"status","label":"Estado","type":"text","required":true},{"key":"dispatched_at","label":"Data de expedição","type":"text"},{"key":"received_at","label":"Data de recepção","type":"text"}]'::jsonb),
 ('GENERAL_STOCK_COUNT','Folha de inventário físico','report','GINV','inventory.general.count.manage',
  '[{"key":"count_number","label":"Número do inventário","type":"text","required":true},{"key":"warehouse","label":"Armazém","type":"text","required":true},{"key":"lines_text","label":"Contagem por artigo e lote","type":"textarea","required":true},{"key":"notes","label":"Observações","type":"textarea"},{"key":"status","label":"Estado","type":"text","required":true}]'::jsonb),
 ('GENERAL_STOCK_ADJUSTMENT','Auto de divergências e regularização de stock','administrative','GAJU','inventory.general.count.approve',
  '[{"key":"count_number","label":"Inventário de origem","type":"text","required":true},{"key":"warehouse","label":"Armazém","type":"text","required":true},{"key":"lines_text","label":"Divergências e ajustes aplicados","type":"textarea","required":true},{"key":"review_notes","label":"Parecer de revisão","type":"textarea"},{"key":"posted_at","label":"Data de regularização","type":"text"},{"key":"posted_by","label":"Responsável pela regularização","type":"text"}]'::jsonb),
 ('GENERAL_STOCK_RETURN','Guia de devolução de materiais','administrative','GDEV','inventory.general.return.manage',
  '[{"key":"movement_reference","label":"Referência da devolução","type":"text","required":true},{"key":"source_issue_reference","label":"Saída original","type":"text","required":true},{"key":"item","label":"Artigo","type":"text","required":true},{"key":"lot_number","label":"Lote","type":"text"},{"key":"quantity","label":"Quantidade devolvida","type":"text","required":true},{"key":"reason","label":"Motivo da devolução","type":"textarea","required":true}]'::jsonb),
 ('GENERAL_STOCK_QUARANTINE','Auto de colocação ou libertação de quarentena','administrative','GQRT','inventory.general.quarantine.manage',
  '[{"key":"movement_reference","label":"Referência do movimento","type":"text","required":true},{"key":"item","label":"Artigo","type":"text","required":true},{"key":"lot_number","label":"Lote","type":"text"},{"key":"quantity","label":"Quantidade afectada","type":"text","required":true},{"key":"operation","label":"Operação","type":"text","required":true},{"key":"reason","label":"Motivo","type":"textarea","required":true}]'::jsonb),
 ('GENERAL_STOCK_POSITION','Relatório de posição de stock do Armazém Geral','report','GSTK','inventory.general.read',
  '[{"key":"report_period","label":"Data e hora de referência","type":"text","required":true},{"key":"warehouse_filter","label":"Âmbito dos armazéns","type":"text","required":true},{"key":"lines_text","label":"Posição por artigo e lote","type":"textarea","required":true},{"key":"total_lots","label":"Total de lotes","type":"text"},{"key":"total_quantity","label":"Quantidade física total","type":"text"}]'::jsonb)
)
INSERT INTO documents.document_templates
 (organization_id,document_code,display_name,category,numbering_prefix,next_number,enabled,paper_size,orientation,template_config,version,updated_at)
SELECT o.id,c.document_code,c.display_name,c.category,c.numbering_prefix,1,true,'A4','portrait',
 jsonb_build_object(
  'show_logo',true,'show_header',true,'show_patient',false,'show_department',true,
  'show_professional',false,'show_signature',false,'show_footer',true,
  'module_key','inventory','required_permission',c.required_permission,
  'patient_required',false,'requires_signature',false,'fields',c.fields,'catalog_version',1
 ),1,now()
FROM core.organizations o CROSS JOIN catalog c
WHERE o.status='active'
ON CONFLICT (organization_id,document_code) DO UPDATE
 SET display_name=EXCLUDED.display_name,
     category=EXCLUDED.category,
     numbering_prefix=EXCLUDED.numbering_prefix,
     enabled=true,
     template_config=coalesce(documents.document_templates.template_config,'{}'::jsonb)||EXCLUDED.template_config,
     version=greatest(documents.document_templates.version,EXCLUDED.version),
     updated_at=now();

COMMIT;
