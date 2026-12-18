-- A provider application created from an authenticated account must carry the ID
-- number and the uploaded ID document. The form already requires them; this makes
-- the database enforce it too. Legacy anonymous applications are unaffected.
drop policy if exists provider_applications_insert_own on public.provider_applications;
create policy provider_applications_insert_own
  on public.provider_applications for insert to authenticated
  with check (
    (select auth.uid()) = user_id
    and accepted_terms = true
    and status = 'pending'
    and nullif(btrim(id_number), '') is not null
    and nullif(btrim(id_document_path), '') is not null
    and id_document_path like (select auth.uid())::text || '/%'
  );
