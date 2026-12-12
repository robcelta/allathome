-- Provisional categories and provider cancellation defaults; final rules belong in legal terms.
create table public.service_categories (
  id uuid primary key default gen_random_uuid(),
  slug text unique not null,
  name text not null,
  sort_order integer not null default 0,
  requires_certification boolean not null default false
);

create table public.services (
  id uuid primary key default gen_random_uuid(),
  category_id uuid not null references public.service_categories(id) on delete cascade,
  slug text unique not null,
  name text not null,
  sort_order integer default 0,
  is_active boolean not null default true
);
create index services_category_id_idx on public.services (category_id);

create table public.provider_services (
  id uuid primary key default gen_random_uuid(),
  provider_user_id uuid not null references auth.users(id) on delete cascade,
  service_id uuid not null references public.services(id) on delete cascade,
  price numeric(12,2) not null check (price >= 0),
  currency text not null default 'ARS' check (currency in ('ARS', 'USD', 'VES')),
  is_active boolean not null default true,
  created_at timestamptz default now(),
  updated_at timestamptz default now(),
  unique (provider_user_id, service_id)
);
create index provider_services_provider_user_id_idx on public.provider_services (provider_user_id);
create index provider_services_service_id_idx on public.provider_services (service_id);

create table public.provider_settings (
  user_id uuid primary key references auth.users(id) on delete cascade,
  billing_model text not null default 'per_job' check (billing_model in ('per_job', 'monthly')),
  cancellation_window_hours integer not null default 24 check (cancellation_window_hours between 0 and 720),
  customer_cancellation_penalty_pct integer not null default 50 check (customer_cancellation_penalty_pct between 0 and 100),
  provider_cancellation_penalty_pct integer not null default 50 check (provider_cancellation_penalty_pct between 0 and 100),
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

create table public.provider_credentials (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  kind text not null check (kind in ('certification', 'reference', 'other')),
  title text not null,
  notes text,
  file_path text,
  verified boolean not null default false,
  created_at timestamptz default now()
);
create index provider_credentials_user_id_idx on public.provider_credentials (user_id);
create index provider_listings_user_id_idx on public.provider_listings (user_id);

create trigger provider_services_set_updated_at before update on public.provider_services
  for each row execute function private.set_profile_updated_at();
create trigger provider_settings_set_updated_at before update on public.provider_settings
  for each row execute function private.set_profile_updated_at();

-- The listing's user_id and is_published columns are not granted to clients.
-- Return only the publication test, without exposing either restricted column.
create function private.has_published_provider_listing(provider_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select (select auth.uid()) is not null and exists (
    select 1 from public.provider_listings l
    where l.user_id = provider_id and l.is_published = true
  );
$$;
revoke all on function private.has_published_provider_listing(uuid) from public, anon, authenticated;
grant usage on schema private to authenticated;
grant execute on function private.has_published_provider_listing(uuid) to authenticated;

alter table public.service_categories enable row level security;
alter table public.services enable row level security;
alter table public.provider_services enable row level security;
alter table public.provider_settings enable row level security;
alter table public.provider_credentials enable row level security;

revoke all on public.service_categories, public.services, public.provider_services,
  public.provider_settings, public.provider_credentials from anon, authenticated;
grant select (id, slug, name, sort_order, requires_certification) on public.service_categories to anon, authenticated;
grant select (id, category_id, slug, name, sort_order, is_active) on public.services to anon, authenticated;
grant select (id, provider_user_id, service_id, price, currency, is_active, created_at, updated_at) on public.provider_services to authenticated;
grant insert (provider_user_id, service_id, price, currency, is_active) on public.provider_services to authenticated;
grant update (service_id, price, currency, is_active) on public.provider_services to authenticated;
grant delete on public.provider_services to authenticated;
grant select (user_id, billing_model, cancellation_window_hours, customer_cancellation_penalty_pct, provider_cancellation_penalty_pct, created_at, updated_at) on public.provider_settings to authenticated;
grant insert (user_id, billing_model, cancellation_window_hours, customer_cancellation_penalty_pct, provider_cancellation_penalty_pct) on public.provider_settings to authenticated;
grant update (billing_model, cancellation_window_hours, customer_cancellation_penalty_pct, provider_cancellation_penalty_pct) on public.provider_settings to authenticated;
grant select (id, user_id, kind, title, notes, file_path, verified, created_at) on public.provider_credentials to authenticated;
grant insert (user_id, kind, title, notes, file_path) on public.provider_credentials to authenticated;
grant delete on public.provider_credentials to authenticated;
grant select, insert, update, delete on public.service_categories, public.services, public.provider_services,
  public.provider_settings, public.provider_credentials to service_role;

create policy service_categories_read on public.service_categories for select to anon, authenticated using (true);
create policy services_read on public.services for select to anon, authenticated using (true);
create policy provider_services_read on public.provider_services for select to authenticated
  using ((select auth.uid()) = provider_user_id or (is_active and private.has_published_provider_listing(provider_user_id)));
create policy provider_services_insert on public.provider_services for insert to authenticated
  with check ((select auth.uid()) = provider_user_id);
create policy provider_services_update on public.provider_services for update to authenticated
  using ((select auth.uid()) = provider_user_id) with check ((select auth.uid()) = provider_user_id);
create policy provider_services_delete on public.provider_services for delete to authenticated
  using ((select auth.uid()) = provider_user_id);
create policy provider_settings_read on public.provider_settings for select to authenticated
  using ((select auth.uid()) = user_id or private.has_published_provider_listing(user_id));
create policy provider_settings_insert on public.provider_settings for insert to authenticated
  with check ((select auth.uid()) = user_id);
create policy provider_settings_update on public.provider_settings for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy provider_credentials_read on public.provider_credentials for select to authenticated
  using ((select auth.uid()) = user_id);
create policy provider_credentials_insert on public.provider_credentials for insert to authenticated
  with check ((select auth.uid()) = user_id and verified = false
    and (file_path is null or left(file_path, length((select auth.uid())::text) + 1) = (select auth.uid())::text || '/'));
create policy provider_credentials_delete on public.provider_credentials for delete to authenticated
  using ((select auth.uid()) = user_id);

insert into public.service_categories (slug, name, sort_order, requires_certification) values
  ('limpieza', 'Limpieza e higiene del hogar', 1, false),
  ('reparaciones', 'Reparaciones del hogar', 2, false),
  ('electricidad-gas', 'Electricistas y gasistas', 3, true),
  ('aire-acondicionado', 'Aire acondicionado', 4, false),
  ('mascotas', 'Cuidado de mascotas', 5, false),
  ('veterinaria', 'Veterinaria', 6, true),
  ('belleza', 'Belleza y cuidado personal', 7, false),
  ('mudanzas', 'Mudanzas', 8, false);
