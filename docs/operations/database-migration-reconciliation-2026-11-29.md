# NOVA HOSPITAL ERP — Reconciliação do histórico de migrações

**Data da auditoria:** 2026-11-29  
**Projecto Supabase:** `kpeoczaqxucumgunfweq`  
**Repositório:** `comercialavenidaluanda-dotcom/NOVA-HOSPITAL-ERP` (`main`)

## Resultado

- Migrações registadas como aplicadas no Supabase: **216**.
- Ficheiros SQL encontrados em `supabase/migrations`: **31**.
- Migrações sem ficheiro correspondente por nome normalizado: **188**.

> Este inventário é apenas documental. Não executa, reverte, renumera nem altera migrações, tabelas, políticas ou dados. A correspondência por nome é indicativa; ficheiros com nomes diferentes podem conter SQL equivalente e exigem comparação do conteúdo.

## Regra de segurança

1. Não executar novamente migrações já registadas em `supabase_migrations.schema_migrations`.
2. Não criar ficheiros SQL reconstruídos por suposição.
3. Recuperar SQL original a partir de commits, backups ou histórico de execução antes de completar o arquivo.
4. Para novas alterações, usar uma migração incremental com versão superior à última versão aplicada e adicioná-la ao GitHub no mesmo ciclo.
5. Antes de qualquer backfill, comparar esquema, funções, triggers, RLS e dados existentes.

## Migrações aplicadas sem ficheiro correspondente por nome

| Versão Supabase | Nome registado |
|---|---|
| `20261106093426` | `nova_hospital_core_v1_0_foundation` |
| `20261106093456` | `nova_hospital_core_v1_0_rls_performance_hardening` |
| `20261106093538` | `nova_hospital_core_v1_0_service_role_api_boundary` |
| `20261106095413` | `nova_hospital_phase2_professionals_services_v1` |
| `20261106095444` | `nova_hospital_phase2_staff_role_templates_v1` |
| `20261106095532` | `nova_hospital_phase2_professional_provisioning_api_v1` |
| `20261106095554` | `nova_hospital_phase2_professional_rpc_gateway_v1` |
| `20261106095638` | `nova_hospital_phase2_professional_invite_preflight_v1` |
| `20261106095706` | `nova_hospital_phase2_role_assignment_guard_v1` |
| `20261106100611` | `nova_psychology_phase1_foundation` |
| `20261106100638` | `nova_psychology_phase1_rls_indexes_hardening` |
| `20261106100702` | `nova_psychology_phase1_pilot_clinics_service_catalog` |
| `20261106101019` | `nova_psychology_phase2_professionals_team_foundation` |
| `20261106101046` | `nova_psychology_phase2_rls_patient_scope` |
| `20261106101118` | `nova_psychology_phase2_directory_api_indexes` |
| `20261106101152` | `nova_psychology_phase2_rls_initplan_hardening` |
| `20261106104416` | `nova_hospital_phase3_central_patient_registry_v1` |
| `20261106104435` | `nova_hospital_phase3_patient_registry_security_hardening_v1` |
| `20261106104728` | `nova_hospital_phase3_patient_registry_api_v1` |
| `20261106104751` | `nova_hospital_phase3_patient_registry_user_context_security_v1` |
| `20261106104825` | `nova_hospital_phase3_patient_registry_backend_only_v1` |
| `20261106105540` | `nova_hospital_phase3_guardians_family_consents_v1` |
| `20261106105549` | `nova_hospital_phase3_guardians_family_fk_index_hardening_v1` |
| `20261106113928` | `nova_hospital_phase3_performance_rls_hardening_v1` |
| `20261106115739` | `nova_hospital_phase4_clinical_core_v1` |
| `20261106115808` | `nova_hospital_phase4_clinical_core_fk_indexes_v1` |
| `20261106120223` | `nova_hospital_phase4_psychology_professional_hospital_link_v1` |
| `20261106120409` | `nova_hospital_phase4_clinical_independent_clinic_scope_v1` |
| `20261106120429` | `nova_hospital_phase4_clinical_scope_audit_indexes_v1` |
| `20261106120741` | `nova_hospital_phase4_psychology_encounter_bridge_v1` |
| `20261106120802` | `nova_hospital_phase4_psychology_encounter_bridge_fk_indexes_v1` |
| `20261106121002` | `nova_hospital_phase5_appointments_registry_and_conflict_guard_v1` |
| `20261106121007` | `nova_hospital_phase5_appointment_trigger_order_v1` |
| `20261106121105` | `nova_hospital_phase5_appointment_checkin_encounter_rpc_v1` |
| `20261106121911` | `nova_hospital_phase4_appointment_event_history_v1` |
| `20261106122055` | `nova_hospital_phase5_professional_availability_v1` |
| `20261106122106` | `nova_hospital_phase5_availability_integrity_guards_v1` |
| `20261106123752` | `nova_hospital_phase5_appointment_availability_engine_v1` |
| `20261106123820` | `nova_hospital_phase5_appointment_availability_engine_precision_v1` |
| `20261106130002` | `nova_hospital_phase5_psychology_checkin_independent_clinic_v1` |
| `20261106130018` | `nova_hospital_phase5_checkin_authorization_order_fix_v1` |
| `20261106130437` | `nova_hospital_phase6_reception_queue_v1` |
| `20261106130839` | `nova_hospital_phase7_patient_intake_guardian_consent_v1` |
| `20261106130846` | `nova_hospital_phase7_patient_intake_constraint_validation_v1` |
| `20261106133728` | `nova_hospital_phase8_patient_directory_medical_id_v1` |
| `20261106134301` | `nova_hospital_phase8_patient_card_and_history_rpcs_v1` |
| `20261106135500` | `nova_hospital_phase9_interop_fhir_r4_patient_v1` |
| `20261106135535` | `nova_hospital_phase9_interop_fhir_patient_least_privilege_v1` |
| `20261106135607` | `nova_hospital_phase9_interop_fhir_patient_pseudonymous_id_v1` |
| `20261106135626` | `nova_hospital_phase9_interop_fhir_patient_content_version_v1` |
| `20261110093959` | `nova_hospital_phase10_inpatient_bed_management_core_v1` |
| `20261110094035` | `nova_hospital_phase10_inpatient_workflow_rpcs_v1` |
| `20261110094057` | `nova_hospital_phase10_inpatient_bed_policy_indexes_and_housekeeping_v1` |
| `20261110094115` | `nova_hospital_phase10_inpatient_fk_index_completion_v1` |
| `20261110094323` | `nova_hospital_phase11_organization_size_and_capacity_onboarding_v1` |
| `20261110094440` | `nova_hospital_phase11_public_onboarding_api_wrappers_v1` |
| `20261110101643` | `nova_hospital_phase11_onboarding_confirmation_and_guardrails_v1` |
| `20261110103909` | `nova_hospital_phase12_institutional_saas_registration_v1` |
| `20261110104112` | `nova_hospital_phase12_org_directory_and_registration_index_v1` |
| `20261110104221` | `nova_hospital_phase12_registration_email_binding_guard_v1` |
| `20261110110603` | `nova_hospital_fix_institutional_contact_email_validation_v1` |
| `20261110140601` | `nova_hospital_phase13_live_org_profile_and_dashboard_v1` |
| `20261110151501` | `professional_reception_clinic_and_schedule_api` |
| `20261110151726` | `harden_reception_rpc_execution` |
| `20261110155155` | `document_configuration_foundation` |
| `20261111052520` | `document_engine_issue_archive_audit` |
| `20261111052655` | `reception_transfer_history_document_templates` |
| `20261111053306` | `enforce_document_engine_only_issuance` |
| `20261111053531` | `scope_reception_operational_document_permissions` |
| `20261111053622` | `issue_arrival_receipt_with_reception_checkin` |
| `20261111054143` | `institutional_preferences_and_private_logo_storage` |
| `20261111055310` | `add_executive_dashboard_analytics` |
| `20261111055555` | `index_dashboard_analytics_date_filters` |
| `20261111060611` | `enable_reception_non_fiscal_document_issuance` |
| `20261111061138` | `integrated_hospital_document_catalog_and_permissions` |
| `20261111061153` | `secure_document_template_catalog_and_department_access` |
| `20261111061222` | `document_reception_flags_and_professional_validation` |
| `20261111061249` | `auto_assign_document_permissions_to_new_roles` |
| `20261111061304` | `scope_document_catalog_and_archive_with_rls` |
| `20261111062606` | `finance_cash_and_invoice_operations_foundation` |
| `20261111062646` | `enable_reception_invoice_authority_with_fiscal_controls` |
| `20261111062703` | `finance_workspace_and_cash_disbursement` |
| `20261111062805` | `correct_finance_workspace_fiscal_readiness_query` |
| `20261111062839` | `secure_finance_receipt_atomic_posting` |
| `20261111062852` | `secure_atomic_fiscal_invoice_finalization` |
| `20261111062938` | `provision_finance_permissions_for_all_institution_roles` |
| `20261111063024` | `audit_finance_cash_invoice_and_payment_events` |
| `20261111063039` | `lock_cash_sessions_and_invoice_ledger_updates` |
| `20261111063837` | `create_accounting_module_core` |
| `20261111063946` | `secure_accounting_workspace_and_period_close` |
| `20261111064008` | `harden_accounting_workspace_and_indexes` |
| `20261111064027` | `restrict_accounting_rpc_execution` |
| `20261111065154` | `agt_einvoicing_saft_engine_foundation` |
| `20261111065520` | `agt_fiscal_document_controls_and_integrity` |
| `20261111072246` | `agt_backend_managed_producer_configuration` |
| `20261111075359` | `fix_clinical_rls_tenant_scope` |
| `20261111080931` | `enforce_clinical_record_patient_scope` |
| `20261111081106` | `scope_clinical_history_to_assigned_departments` |
| `20261111081722` | `add_secure_inpatient_progress_notes` |
| `20261111081739` | `enforce_inpatient_room_bed_capacity` |
| `20261111082321` | `add_institutional_service_catalog` |
| `20261111082654` | `secure_institutional_catalog_context_api` |
| `20261111082737` | `use_invoker_scoped_catalog_context` |
| `20261111082805` | `expose_catalog_context_as_invoker_rpc` |
| `20261111083227` | `link_emergency_visits_to_clinical_episodes` |
| `20261111084207` | `add_scoped_diagnostic_orders_and_results` |
| `20261111084520` | `configure_diagnostic_catalog_parameters_and_validation` |
| `20261112124330` | `restore_agt_workspace_rpc_access` |
| `20261112124553` | `require_verified_agt_series_communication` |
| `20261112124742` | `accounting_saft_preflight_validation_rpc` |
| `20261112125138` | `strengthen_saft_accounting_header_preflight` |
| `20261112125402` | `secure_invoice_draft_pricing_and_vat` |
| `20261112125502` | `add_scoped_invoice_series_picker` |
| `20261112125607` | `restrict_invoice_series_picker_to_authenticated` |
| `20261112130246` | `recalculate_invoice_values_at_fiscal_issue` |
| `20261112130304` | `add_server_invoice_quote_calculator` |
| `20261112130834` | `add_service_level_vat_classification` |
| `20261112130916` | `harden_service_tax_classification_rpc` |
| `20261112131242` | `expose_service_tax_profile_in_invoice_workspace` |
| `20261112152500` | `automate_agt_invoice_tax_calculation_20261112` |
| `20261112152727` | `restrict_saft_preflight_to_authenticated_users` |
| `20261112152941` | `configure_ivatxi_test_issuer_and_test_data_registry` |
| `20261112153159` | `add_safe_test_data_cleanup_preview` |
| `20261112153356` | `allow_walkin_reception_visits_without_appointments` |
| `20261112153447` | `complete_owner_and_physician_emergency_permissions` |
| `20261112154339` | `ot003_lis_specimen_and_ris_imaging_workflow` |
| `20261112154422` | `ot003_split_diagnostic_permissions_and_fk_indexes` |
| `20261112154643` | `ot003_index_diagnostic_workflow_actors` |
| `20261112154820` | `automatic_hospital_registration_number` |
| `20261112154907` | `return_generated_hospital_registration_number_from_intake` |
| `20261112155159` | `ot004_pharmacy_inventory_and_procurement_foundation` |
| `20261112155221` | `ot004_pharmacy_cross_organization_integrity_guards` |
| `20261112155304` | `ot004_transactional_stock_receipt_and_dispensing` |
| `20261112155327` | `ot004_adjust_pharmacy_read_scopes_for_clinical_roles` |
| `20261112155434` | `ot004_secure_public_pharmacy_api` |
| `20261112155514` | `ot004_reduce_pharmacy_rls_policy_overlap_and_index_fks` |
| `20261112155538` | `ot004_pharmacy_purchase_order_workflow` |
| `20261112155606` | `ot004_tune_pharmacy_rls_and_child_indexes` |
| `20261112155615` | `ot004_lock_purchase_order_direct_writes` |
| `20261112155711` | `ot004_split_pharmacy_read_and_write_permissions` |
| `20261113083928` | `ot004_purchase_order_approval_and_receiving` |
| `20261113084349` | `ot005_nursing_assessments_and_shift_handover` |
| `20261113084414` | `ot005_grant_nursing_inpatient_read_scope` |
| `20261113084517` | `ot005_nursing_api_invoker_and_insert_rls` |
| `20261113084533` | `ot005_nursing_invoker_remove_row_locks` |
| `20261113084553` | `ot005_nursing_fk_indexes_and_rls_initplan` |
| `20261114062924` | `ot_007_accounting_fiscal_read_rls` |
| `20261114063157` | `fix_invoice_draft_calculation_without_unverified_tax_profile` |
| `20261114063304` | `fix_invoice_subtotal_discount_and_total_math` |
| `20261114063340` | `block_fiscal_issue_for_simulated_service_prices` |
| `20261125163046` | `finance_invoice_customer_search_scoped` |
| `20261126045422` | `finance_invoice_series_type_alignment` |
| `20261126060819` | `sync_agt_regime_and_complete_medical_tax_classification` |
| `20261126061308` | `nova_service_catalog_reference_link_v1` |
| `20261126062817` | `finance_align_invoice_issue_with_exempt_profile_v1` |
| `20261127062626` | `fix_document_numbering_prefix_collisions` |
| `20261127063740` | `add_non_fiscal_proforma_finalization_pdf_flow` |
| `20261127063845` | `allow_proforma_non_fiscal_finalization` |
| `20261127073353` | `seed_30_hospital_services_pilot_catalog` |
| `20261127085443` | `patient_demographics_and_administrative_profile_v1` |
| `20261127085535` | `patient_demographics_intake_permission_alignment_v1` |
| `20261127085625` | `patient_private_photo_storage_v1` |
| `20261127090329` | `patient_clinical_history_summary_rpc_v1` |
| `20261127090441` | `patient_clinical_history_pharmacy_prescriptions_v1` |
| `20261127090646` | `patient_allergies_and_medication_safety_v1` |
| `20261127090701` | `patient_allergy_write_capability_rpc_v1` |
| `20261127090802` | `patient_allergy_status_review_rpc_v1` |
| `20261127175503` | `fix_tenant_scoping_nursing_and_pharmacy_policies_v1` |
| `20261127175736` | `complete_nursing_shift_handover_workflow_v1` |
| `20261127175833` | `harden_nursing_handover_risk_validation_v1` |
| `20261127175937` | `tighten_nursing_handover_rls_and_invoker_rpcs_v1` |
| `20261127180046` | `harden_nursing_recipient_scope_and_handover_read_v1` |
| `20261127180050` | `grant_internal_nursing_recipient_check_v1` |
| `20261127180114` | `scope_nursing_recipient_directory_in_internal_helper_v1` |
| `20261127211631` | `20261127_document_internal_template_permission_guard` |
| `20261127211711` | `20261127_transfer_bed_document_permissions_and_layout` |
| `20261127222817` | `inpatient_transfer_document_persistent_queue_v1` |
| `20261127222927` | `harden_inpatient_transfer_document_queue_issuance_v1` |
| `20261127222946` | `fix_inpatient_transfer_queue_tenant_policy_scope_v1` |
| `20261129125058` | `nova_hospital_nursing_mar_v1` |
| `20261129125315` | `nova_hospital_nursing_mar_permissions_v1` |
| `20261129125453` | `nova_hospital_nursing_care_plan_v1` |
| `20261129130106` | `ot005_fix_nursing_care_plan_tenant_scope_v1` |
| `20261129130111` | `ot005_harden_nursing_care_item_update_scope_v1` |
| `20261129131154` | `ot005_phase2_functional_objectives_history` |
| `20261129133527` | `ot005_nursing_fluid_balance_v1` |
| `20261129133908` | `ot005_nursing_fluid_balance_category_guard_v1` |
| `20261129142101` | `ot005_lock_mar_high_alert_trigger_function_execution_v1` |

## Ficheiros SQL presentes no GitHub

- `20261127044056_harden_organization_service_catalog_tenant_integrity_v1.sql`
- `20261127044142_prevent_duplicate_active_hospital_service_names_v1.sql`
- `20261127044228_align_service_name_normalization_index_v1.sql`
- `20261127055448_finance_invoice_receipt_atomic_flow_v1.sql`
- `20261127055526_finance_invoice_receipt_integrity_hardening_v1.sql`
- `20261127055600_finance_invoice_receipt_series_readiness_v1.sql`
- `20261127061500_finance_customer_search_security_invoker_v1.sql`
- `20261127062000_finance_correction_drafts_v1.sql`
- `20261127062500_finance_correction_issue_v1.sql`
- `20261127065841_document_authentication_issuer_verification_v2.sql`
- `20261127070000_document_archive_verification_token_v1.sql`
- `20261127074700_finance_proforma_qr_verification_v1.sql`
- `20261127075140_include_institution_admin_in_facility_department_scope_v1.sql`
- `20261127075200_document_verification_anon_rpc_security_v1.sql`
- `20261127075500_document_verification_invoker_rpc_v1.sql`
- `20261127080000_finance_proforma_validity_v1.sql`
- `20261129130200_ot005_harden_care_plan_admission_scope_v2.sql`
- `20261129135142_ot005_nursing_vitals_integrity_and_fluid_balance_summary_v1.sql`
- `20261129135839_ot005_cross_department_inpatient_transfer_and_receiving_v1.sql`
- `20261129135951_ot005_inpatient_transfer_receipt_event_and_history_scope_v1.sql`
- `20261129140000_ot005_nursing_care_plan_tenant_scope_hardening.sql`
- `20261129141000_ot005_mar_prescription_facility_and_medication_scope_v1.sql`
- `20261129142000_ot005_medication_reconciliation_and_administered_route_v1.sql`
- `20261129142315_ot005_inpatient_discharge_clearance_workflow_foundation_v1.sql`
- `20261129142512_ot005_require_all_clearances_before_inpatient_discharge_v1.sql`
- `20261129143000_ot005_medication_safety_context_allergies_high_alert_v1.sql`
- `20261129143013_ot005_physician_discharge_with_atomic_report_v1.sql`
- `20261129144000_ot005_allergy_read_for_active_inpatient_nursing_scope_v1.sql`
- `20261129150000_ot005_high_alert_medication_two_person_verification_v1.sql`
- `20261129151000_ot005_double_verification_expiry_window_v1.sql`
- `20261129153000_ot005_nursing_medication_delay_and_exception_alerts_v1.sql`

## Estado especial OT-005

Os seguintes componentes foram confirmados no Supabase durante a auditoria: circuito de validação de alta, RPC de alta com relatório, contexto de segurança medicamentosa, alertas MAR, dupla verificação e janela de validade de 15 minutos. A existência no banco não substitui a recuperação e o versionamento do SQL original.

**Próxima acção técnica:** recuperar os ficheiros históricos em falta a partir dos commits originais ou backups; até lá, manter o inventário como referência e continuar apenas com novas migrações incrementais.

## Limite da recuperação pelo histórico Git

A consulta ao histórico GitHub filtrado por `supabase/migrations` devolveu 42 commits, todos entre 27 e 29 de Novembro de 2026. Esse histórico não contém evidência suficiente para reconstruir, com segurança, o SQL original de todas as 216 migrações aplicadas desde 6 de Novembro. Os commits recentes podem ajudar a recuperar alterações pontuais, mas não substituem backups ou a fonte original das migrações mais antigas.

Por isso, os 188 registos indicados acima significam **sem correspondência de nome no conjunto actual de 31 ficheiros**, não uma prova de que 188 migrações nunca foram versionadas ou que o esquema esteja incompleto.


---

## Actualização de auditoria — 2026-12-02

Nova leitura do histórico de migrações do projecto Supabase:

- Migrações registadas como aplicadas: **217**.
- Ficheiros SQL na branch principal `main`: **32**.
- Ficheiros SQL distintos encontrados ao inspeccionar `main` e 12 branches de desenvolvimento: **41**.
- Nomes de migração com correspondência exacta entre a base de dados e os ficheiros encontrados: **32**.
- Registos de migração ainda sem ficheiro SQL original recuperado: **185**.

Foram localizados nove ficheiros adicionais apenas em branches de desenvolvimento, incluindo alterações de facturação, AGT, catálogo de serviços, internamento, passagem de turno, balanço hídrico, transferências e lista de espera de camas. Estes ficheiros não foram aplicados novamente nem copiados para `main`.

### Decisão de segurança

1. Não reaplicar qualquer uma das 217 migrações.
2. Não criar SQL histórico por engenharia reversa ou suposição.
3. Preservar os ficheiros encontrados nas branches até revisão de dependências e estado de integração.
4. Para cada nova alteração, criar uma migração incremental, versionada e reversível, registando-a no GitHub no mesmo ciclo.
5. Tratar a função `public.api_can_manage_patient_allergies(uuid,uuid)` como excepção de segurança a rever: o código cliente invoca-a directamente e a função valida `auth.uid()`, o vínculo do paciente à organização e a permissão `clinical.write`. Não revogar a execução nem alterar `SECURITY DEFINER` sem primeiro substituir e testar o fluxo autorizado.
6. Activar a protecção de palavras-passe comprometidas nas definições de Auth do Supabase e repetir o Security Advisor.

### Limites desta actualização

Esta actualização é documental. Não altera o esquema, as políticas RLS, as funções, os dados clínicos, o histórico de migrações ou o deployment de produção.


## Resultado da primeira correcção OT-008 — 2026-12-02

Foi aplicada a migração incremental `20261202063337_ot008_optimize_auth_uid_rls_initplan_v1` ao Supabase e guardado o ficheiro SQL correspondente nesta branch de auditoria.

- Dez políticas RLS foram actualizadas para avaliar `auth.uid()` por subconsulta escalar, preservando os predicados de organização, unidade, departamento, paciente e permissões.
- O Supabase Performance Advisor deixou de apresentar o aviso **Auth RLS Initialization Plan** para estas políticas.
- Permanecem os avisos de índice duplicado e políticas permissivas sobrepostas; não foram alterados.
- A contagem de migrações aplicadas passou para **218**.
- O ficheiro de migração foi versionado na branch `audit/ot008-reconciliation-2026-12-02`; não foi publicado em `main` nem desencadeou deployment de produção.

### Pendências de segurança

- Activar a protecção contra palavras-passe comprometidas nas definições Auth do Supabase.
- Rever a função `public.api_can_manage_patient_allergies(uuid,uuid)` sem remover o fluxo de autorização actualmente usado pelo frontend.
- Rever as cinco tabelas sem políticas RLS explícitas e confirmar que permanecem inacessíveis por vias directas não autorizadas.


## Segunda correcção OT-008 — 2026-12-02

Foi aplicada a migração incremental `20261202063554_ot008_remove_duplicate_patient_name_index_v1`.

- Confirmados dois índices não únicos, válidos e com definição idêntica em `patient.records`.
- Nenhum dos índices suportava uma constraint.
- Mantido `patient_records_org_name_idx` e removido apenas `patient_records_org_name_search_idx`.
- A tabela tinha quatro registos e não foi alterada qualquer linha.
- O Performance Advisor deixou de apresentar o aviso **Duplicate Index**.

Permanece o aviso **Multiple Permissive Policies** em 12 ocorrências. Estas políticas exigem análise semântica individual antes de qualquer consolidação, porque podem representar caminhos de autorização distintos.


## Estado consolidado após OT-008 — 2026-12-02

- Migrações aplicadas no Supabase: **219**.
- Ficheiros SQL na branch `main`: **34**.
- Ficheiros SQL distintos identificados entre `main` e branches inspeccionadas: **42**.
- Correspondências de nome com migrações aplicadas: **34**.
- Migrações históricas sem ficheiro SQL original recuperado: **185**.

### Revisão das tabelas com RLS sem políticas

As cinco tabelas assinaladas pelo Security Advisor foram verificadas quanto a privilégios directos. Os papéis `anon` e `authenticated` não têm privilégios directos de SELECT, INSERT, UPDATE ou DELETE sobre essas tabelas. A ausência de políticas é, portanto, compatível com o desenho de acesso indirecto por funções privilegiadas; manter sem alterações até revisão dos respectivos RPCs.

### Revisão das políticas permissivas sobrepostas

As 12 ocorrências do Performance Advisor correspondem a políticas com finalidades e condições de acesso diferentes, incluindo gestão versus leitura, acesso clínico geral versus Psicologia, emissão documental por permissões de template e leitura de movimentos na origem ou destino. Não foram consolidadas automaticamente para evitar alteração acidental do conjunto de utilizadores autorizados.

### Estado de segurança pendente

- A função `public.api_can_manage_patient_allergies(uuid,uuid)` é chamada pelo frontend e valida a sessão, a organização, o paciente e a permissão clínica. Mantém-se sem alteração até existir substituição funcional testada.
- A protecção de palavras-passe comprometidas permanece desactivada e requer configuração no Auth do Supabase.
- Não foram detectados avisos críticos pelo Security Advisor.
