-- OT-020: align purchase document issuance with procurement duties.
BEGIN;
UPDATE documents.document_templates
SET template_config=jsonb_set(template_config,'{required_permission}',to_jsonb('procurement.requisition.create'::text),true),
    updated_at=now(), version=version+1
WHERE document_code='PURCHASE_REQUEST'
  AND template_config->>'module_key'='procurement';

UPDATE documents.document_templates
SET template_config=jsonb_set(template_config,'{required_permission}',to_jsonb('procurement.requisition.approve'::text),true),
    updated_at=now(), version=version+1
WHERE document_code='PURCHASE_APPROVAL'
  AND template_config->>'module_key'='procurement';

UPDATE documents.document_templates
SET template_config=jsonb_set(template_config,'{required_permission}',to_jsonb('procurement.order.approve'::text),true),
    updated_at=now(), version=version+1
WHERE document_code='PURCHASE_ORDER'
  AND template_config->>'module_key'='procurement';

UPDATE documents.document_templates
SET template_config=jsonb_set(template_config,'{required_permission}',to_jsonb('procurement.receipt.manage'::text),true),
    updated_at=now(), version=version+1
WHERE document_code='PURCHASE_RECEIPT'
  AND template_config->>'module_key'='procurement';

UPDATE documents.document_templates
SET template_config=jsonb_set(template_config,'{required_permission}',to_jsonb('procurement.quote.manage'::text),true),
    updated_at=now(), version=version+1
WHERE document_code='PURCHASE_COMPARATIVE_MAP'
  AND template_config->>'module_key'='procurement';
COMMIT;