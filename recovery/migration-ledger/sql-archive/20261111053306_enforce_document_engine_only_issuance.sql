
drop policy if exists issued_documents_insert on documents.issued_documents;
revoke insert on documents.issued_documents from authenticated;
