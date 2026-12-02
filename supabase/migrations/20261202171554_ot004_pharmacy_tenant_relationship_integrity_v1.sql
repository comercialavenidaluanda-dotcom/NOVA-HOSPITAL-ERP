-- Reconciliation copy of the migration already applied to the database.
-- Adds tenant-composite keys and foreign keys to prevent cross-organization links.
-- Definitions were recovered from pg_constraint / pg_get_constraintdef on 2026-12-02.

ALTER TABLE pharmacy.stock_locations
  ADD CONSTRAINT stock_locations_org_id_id_uk UNIQUE (organization_id, id);
ALTER TABLE pharmacy.medications
  ADD CONSTRAINT medications_org_id_id_uk UNIQUE (organization_id, id);
ALTER TABLE pharmacy.stock_lots
  ADD CONSTRAINT stock_lots_org_id_id_uk UNIQUE (organization_id, id);
ALTER TABLE pharmacy.stock_transfers
  ADD CONSTRAINT stock_transfers_org_id_id_uk UNIQUE (organization_id, id);
ALTER TABLE pharmacy.dispenses
  ADD CONSTRAINT dispenses_org_id_id_uk UNIQUE (organization_id, id);
ALTER TABLE pharmacy.prescriptions
  ADD CONSTRAINT prescriptions_org_id_id_uk UNIQUE (organization_id, id);
ALTER TABLE pharmacy.purchase_orders
  ADD CONSTRAINT purchase_orders_org_id_id_uk UNIQUE (organization_id, id);

ALTER TABLE pharmacy.stock_lots
  ADD CONSTRAINT stock_lots_org_location_fk
  FOREIGN KEY (organization_id, stock_location_id)
  REFERENCES pharmacy.stock_locations (organization_id, id);

ALTER TABLE pharmacy.stock_transfers
  ADD CONSTRAINT stock_transfers_org_source_location_fk
  FOREIGN KEY (organization_id, source_location_id)
  REFERENCES pharmacy.stock_locations (organization_id, id);
ALTER TABLE pharmacy.stock_transfers
  ADD CONSTRAINT stock_transfers_org_destination_location_fk
  FOREIGN KEY (organization_id, destination_location_id)
  REFERENCES pharmacy.stock_locations (organization_id, id);

ALTER TABLE pharmacy.stock_transfer_items
  ADD CONSTRAINT stock_transfer_items_org_transfer_fk
  FOREIGN KEY (organization_id, transfer_id)
  REFERENCES pharmacy.stock_transfers (organization_id, id);
ALTER TABLE pharmacy.stock_transfer_items
  ADD CONSTRAINT stock_transfer_items_org_source_lot_fk
  FOREIGN KEY (organization_id, source_stock_lot_id)
  REFERENCES pharmacy.stock_lots (organization_id, id);
ALTER TABLE pharmacy.stock_transfer_items
  ADD CONSTRAINT stock_transfer_items_org_medication_fk
  FOREIGN KEY (organization_id, medication_id)
  REFERENCES pharmacy.medications (organization_id, id);

ALTER TABLE pharmacy.dispenses
  ADD CONSTRAINT dispenses_org_location_fk
  FOREIGN KEY (organization_id, stock_location_id)
  REFERENCES pharmacy.stock_locations (organization_id, id);
ALTER TABLE pharmacy.dispenses
  ADD CONSTRAINT dispenses_org_prescription_fk
  FOREIGN KEY (organization_id, prescription_id)
  REFERENCES pharmacy.prescriptions (organization_id, id);

ALTER TABLE pharmacy.dispense_items
  ADD CONSTRAINT dispense_items_org_dispense_fk
  FOREIGN KEY (organization_id, dispense_id)
  REFERENCES pharmacy.dispenses (organization_id, id);
ALTER TABLE pharmacy.dispense_items
  ADD CONSTRAINT dispense_items_org_lot_fk
  FOREIGN KEY (organization_id, stock_lot_id)
  REFERENCES pharmacy.stock_lots (organization_id, id);
ALTER TABLE pharmacy.dispense_items
  ADD CONSTRAINT dispense_items_org_medication_fk
  FOREIGN KEY (organization_id, medication_id)
  REFERENCES pharmacy.medications (organization_id, id);

ALTER TABLE pharmacy.prescription_items
  ADD CONSTRAINT prescription_items_org_prescription_fk
  FOREIGN KEY (organization_id, prescription_id)
  REFERENCES pharmacy.prescriptions (organization_id, id);
ALTER TABLE pharmacy.prescription_items
  ADD CONSTRAINT prescription_items_org_medication_fk
  FOREIGN KEY (organization_id, medication_id)
  REFERENCES pharmacy.medications (organization_id, id);

ALTER TABLE pharmacy.purchase_order_items
  ADD CONSTRAINT purchase_order_items_org_order_fk
  FOREIGN KEY (organization_id, purchase_order_id)
  REFERENCES pharmacy.purchase_orders (organization_id, id);
ALTER TABLE pharmacy.purchase_order_items
  ADD CONSTRAINT purchase_order_items_org_medication_fk
  FOREIGN KEY (organization_id, medication_id)
  REFERENCES pharmacy.medications (organization_id, id);
