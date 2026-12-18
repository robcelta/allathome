-- Customers are NOT asked for an ID at sign-up (to avoid friction). It is required
-- the first time they request a service. Enforced in the database, not only the UI.

-- ───────────────────────── Table ─────────────────────────
-- Kept apart from public.profiles so the ID number never rides on profile grants.
create table if not exists public.customer_identity_documents (
  user_id uuid primary key references auth.users(id) on delete cascade,
  document_type text not null check (document_type in ('cedula', 'dni', 'pasaporte', 'otro')),
  document_number text not null check (length(btrim(document_number)) between 4 and 40),
  document_path text not null,
  verified_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.customer_identity_documents enable row level security;
revoke all on table public.customer_identity_documents from anon, authenticated;
-- Owner can read their own row and write only the data fields (never verified_at).
grant select (user_id, document_type, document_number, document_path, verified_at, created_at, updated_at)
  on table public.customer_identity_documents to authenticated;
grant insert (user_id, document_type, document_number, document_path)
  on table public.customer_identity_documents to authenticated;
grant update (document_type, document_number, document_path)
  on table public.customer_identity_documents to authenticated;
grant select, insert, update, delete on table public.customer_identity_documents to service_role;

drop policy if exists customer_identity_select_own on public.customer_identity_documents;
create policy customer_identity_select_own on public.customer_identity_documents
  for select to authenticated using ((select auth.uid()) = user_id);
drop policy if exists customer_identity_insert_own on public.customer_identity_documents;
create policy customer_identity_insert_own on public.customer_identity_documents
  for insert to authenticated with check ((select auth.uid()) = user_id);
drop policy if exists customer_identity_update_own on public.customer_identity_documents;
create policy customer_identity_update_own on public.customer_identity_documents
  for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

drop trigger if exists customer_identity_set_updated_at on public.customer_identity_documents;
create trigger customer_identity_set_updated_at
  before update on public.customer_identity_documents
  for each row execute function private.set_profile_updated_at();

-- ───────────────────────── Private storage bucket ─────────────────────────
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('identity-documents', 'identity-documents', false, 10485760,
        array['image/jpeg', 'image/png', 'application/pdf'])
on conflict (id) do nothing;

-- Each user touches only objects under their own auth UUID folder. Providers
-- and other customers have no access.
drop policy if exists identity_documents_insert_own on storage.objects;
create policy identity_documents_insert_own on storage.objects
  for insert to authenticated
  with check (bucket_id = 'identity-documents' and (storage.foldername(name))[1] = (select auth.uid())::text);
drop policy if exists identity_documents_select_own on storage.objects;
create policy identity_documents_select_own on storage.objects
  for select to authenticated
  using (bucket_id = 'identity-documents' and (storage.foldername(name))[1] = (select auth.uid())::text);
drop policy if exists identity_documents_delete_own on storage.objects;
create policy identity_documents_delete_own on storage.objects
  for delete to authenticated
  using (bucket_id = 'identity-documents' and (storage.foldername(name))[1] = (select auth.uid())::text);

-- ───────────────────────── Gate on service requests ─────────────────────────
create or replace function private.require_customer_identity()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if not exists (
    select 1 from public.customer_identity_documents d where d.user_id = new.customer_id
  ) then
    raise exception 'identity_document_required' using errcode = 'P0001';
  end if;
  return new;
end;
$function$;
revoke all on function private.require_customer_identity() from public, anon, authenticated;

drop trigger if exists service_requests_require_identity on public.service_requests;
create trigger service_requests_require_identity
  before insert on public.service_requests
  for each row execute function private.require_customer_identity();
