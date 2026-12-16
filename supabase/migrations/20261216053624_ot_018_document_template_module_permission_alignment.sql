-- OT-018: align document-template visibility and issuance with the existing module permissions.
-- Procurement documents remain restricted to the existing administrative document permission until
-- a general procurement permission matrix is defined and assigned to institution roles.
UPDATE documents.document_templates t
SET template_config = jsonb_set(
  t.template_config,
  '{required_permission}',
  to_jsonb(m.permission_code),
  true
),
updated_at=now()
FROM (VALUES
 ('ASSET_REGISTER','maintenance.asset.manage'),
 ('ASSET_ASSIGNMENT','maintenance.asset.manage'),
 ('MAINTENANCE_REQUEST','maintenance.request.create'),
 ('MAINTENANCE_WORK_ORDER','maintenance.work_order.assign'),
 ('MAINTENANCE_PREVENTIVE_PLAN','maintenance.plan.manage'),
 ('MAINTENANCE_INTERVENTION_REPORT','maintenance.work_order.execute'),
 ('MAINTENANCE_ACCEPTANCE','maintenance.work_order.validate'),
 ('HELPDESK_TICKET','it.support.request.create'),
 ('HELPDESK_DIAGNOSIS','it.support.ticket.manage'),
 ('HELPDESK_WORK_ORDER','it.support.ticket.assign'),
 ('HELPDESK_RESOLUTION','it.support.ticket.resolve'),
 ('HELPDESK_SLA_REPORT','it.support.sla.manage')
) AS m(document_code,permission_code)
WHERE t.document_code=m.document_code
  AND t.template_config->>'module_key' IN ('maintenance','helpdesk')
  AND EXISTS (SELECT 1 FROM core.permissions p WHERE p.permission_code=m.permission_code);
