-- Canonical account profiles for customer and provider signups.
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  role text not null default 'customer' check (role in ('customer', 'provider')),
  full_name text not null default '',
  email text,
  phone text,
  country text,
  city text,
  hubspot_contact_id text,
  hubspot_synced_at timestamptz,
  hubspot_sync_status text not null default 'pending'
    check (hubspot_sync_status in ('pending', 'synced', 'failed')),
  hubspot_sync_error text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

revoke all on table public.profiles from anon, authenticated;
grant select (id, role, full_name, email, phone, country, city, created_at, updated_at)
  on table public.profiles to authenticated;
grant insert (id, role, full_name, email, phone, country, city)
  on table public.profiles to authenticated;
grant update (role, full_name, email, phone, country, city)
  on table public.profiles to authenticated;
grant select, insert, update on table public.profiles to service_role;

drop policy if exists profiles_select_own on public.profiles;
create policy profiles_select_own
  on public.profiles for select to authenticated
  using ((select auth.uid()) = id);

drop policy if exists profiles_insert_own on public.profiles;
create policy profiles_insert_own
  on public.profiles for insert to authenticated
  with check (
    (select auth.uid()) = id
    and role in ('customer', 'provider')
  );

drop policy if exists profiles_update_own on public.profiles;
create policy profiles_update_own
  on public.profiles for update to authenticated
  using ((select auth.uid()) = id)
  with check (
    (select auth.uid()) = id
    and role in ('customer', 'provider')
  );

create or replace function private.set_profile_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
  new.updated_at := now();
  return new;
end;
$function$;

revoke all on function private.set_profile_updated_at() from public, anon, authenticated;
drop trigger if exists profiles_set_updated_at on public.profiles;
create trigger profiles_set_updated_at
  before update on public.profiles
  for each row execute function private.set_profile_updated_at();

-- Create a profile for every Auth account; role is a user-selected workspace type,
-- not an authorization claim. RLS continues to enforce row ownership.
create or replace function private.sync_auth_user_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  selected_role text;
  selected_name text;
begin
  selected_role := case
    when new.raw_user_meta_data ->> 'intended_role' = 'provider' then 'provider'
    else 'customer'
  end;
  selected_name := coalesce(
    nullif(new.raw_user_meta_data ->> 'full_name', ''),
    nullif(new.raw_user_meta_data ->> 'name', ''),
    ''
  );

  insert into public.profiles (id, role, full_name, email)
  values (new.id, selected_role, selected_name, new.email)
  on conflict (id) do update
    set email = excluded.email,
        full_name = case
          when public.profiles.full_name = '' then excluded.full_name
          else public.profiles.full_name
        end,
        updated_at = now();

  return new;
end;
$function$;

revoke all on function private.sync_auth_user_profile() from public, anon, authenticated;
drop trigger if exists allathome_sync_auth_user_profile on auth.users;
create trigger allathome_sync_auth_user_profile
  after insert or update of email on auth.users
  for each row execute function private.sync_auth_user_profile();

-- Link authenticated provider applications to their account while retaining the
-- anonymous insert policy used by the legacy public Webstudio form.
alter table public.provider_applications
  add column if not exists user_id uuid references auth.users(id) on delete set null;

create index if not exists provider_applications_user_id_idx
  on public.provider_applications (user_id);

revoke all on table public.provider_applications from authenticated;
grant select (
  id, user_id, created_at, full_name, email, phone, address, postal_code,
  id_number, service, experience_years, availability, id_document_path,
  documents, accepted_terms, status, country, city
) on table public.provider_applications to authenticated;
grant insert (
  user_id, full_name, email, phone, address, postal_code, id_number, service,
  experience_years, availability, id_document_path, documents, accepted_terms,
  country, city
) on table public.provider_applications to authenticated;

drop policy if exists provider_applications_select_own on public.provider_applications;
create policy provider_applications_select_own
  on public.provider_applications for select to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists provider_applications_insert_own on public.provider_applications;
create policy provider_applications_insert_own
  on public.provider_applications for insert to authenticated
  with check (
    (select auth.uid()) = user_id
    and accepted_terms = true
    and status = 'pending'
  );

-- The provider-documents bucket is private. Authenticated users may access only
-- objects stored under their own auth UUID folder.
drop policy if exists provider_documents_insert_own on storage.objects;
create policy provider_documents_insert_own
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'provider-documents'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists provider_documents_select_own on storage.objects;
create policy provider_documents_select_own
  on storage.objects for select to authenticated
  using (
    bucket_id = 'provider-documents'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists provider_documents_delete_own on storage.objects;
create policy provider_documents_delete_own
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'provider-documents'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

-- Replace the hard-coded service-role JWT in the existing DB webhook trigger
-- with a high-entropy secret held by Vault. The matching Edge Function verifies
-- it via a service-role-only RPC.
do $block$
begin
  if not exists (
    select 1 from vault.secrets where name = 'aah-provider-webhook-secret'
  ) then
    perform vault.create_secret(
      encode(extensions.gen_random_bytes(32), 'hex'),
      'aah-provider-webhook-secret',
      'Authentication for the provider-application database webhook'
    );
  end if;
end;
$block$;

create or replace function public.verify_aah_provider_webhook_secret(candidate_secret text)
returns boolean
language sql
security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from vault.decrypted_secrets
    where name = 'aah-provider-webhook-secret'
      and decrypted_secret = candidate_secret
  );
$function$;

revoke all on function public.verify_aah_provider_webhook_secret(text)
  from public, anon, authenticated;
grant execute on function public.verify_aah_provider_webhook_secret(text)
  to service_role;

create or replace function private.notify_provider_application_securely()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  webhook_secret text;
begin
  select decrypted_secret
    into webhook_secret
    from vault.decrypted_secrets
    where name = 'aah-provider-webhook-secret'
    limit 1;

  if webhook_secret is null then
    raise exception 'Provider webhook secret is not configured';
  end if;

  perform net.http_post(
    url := 'https://xwkkbxqikawsscwfotll.supabase.co/functions/v1/resend-supabase-webhook-v2',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-aah-webhook-secret', webhook_secret
    ),
    body := jsonb_build_object(
      'source', 'provider_application',
      'record', to_jsonb(new)
    ),
    timeout_milliseconds := 5000
  );

  return new;
end;
$function$;

revoke all on function private.notify_provider_application_securely()
  from public, anon, authenticated;

drop trigger if exists "notify-provider-application" on public.provider_applications;
create trigger "notify-provider-application"
  after insert on public.provider_applications
  for each row execute function private.notify_provider_application_securely();
