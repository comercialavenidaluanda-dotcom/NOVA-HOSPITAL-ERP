
drop trigger if exists appointments_sync_master_patient on psychology.appointments;
drop trigger if exists appointments_prevent_overlap on psychology.appointments;

create trigger a_appointments_sync_master_patient
before insert or update of patient_id, organization_id, master_patient_id
on psychology.appointments
for each row execute function psychology.sync_appointment_master_patient();

create trigger z_appointments_prevent_overlap
before insert or update of organization_id, patient_id, professional_id, starts_at, ends_at, status
on psychology.appointments
for each row execute function psychology.prevent_appointment_overlap();
