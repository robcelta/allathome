-- Marketplace catalog (4 categories from the AAH flow diagram), provider tariffs,
-- provider billing/cancellation settings and provider credentials.
-- Idempotent: safe whether or not an earlier draft of these tables was applied.

-- ───────────────────────── Catalog ─────────────────────────
create table if not exists public.service_categories (
  id uuid primary key default gen_random_uuid(),
  slug text unique not null,
  name text not null,
  sort_order int not null default 0,
  is_active boolean not null default true
);
alter table public.service_categories add column if not exists is_active boolean not null default true;
-- Certification is required per service, not per category.
alter table public.service_categories drop column if exists requires_certification;

create table if not exists public.services (
  id uuid primary key default gen_random_uuid(),
  category_id uuid not null references public.service_categories(id) on delete cascade,
  slug text unique not null,
  name text not null,
  sort_order int not null default 0,
  is_active boolean not null default true
);
alter table public.services add column if not exists subgroup text;
alter table public.services add column if not exists price_unit text not null default 'fixed';
alter table public.services add column if not exists requires_certification boolean not null default false;
alter table public.services add column if not exists allows_custom_description boolean not null default false;
alter table public.services drop constraint if exists services_price_unit_check;
alter table public.services add constraint services_price_unit_check
  check (price_unit in ('fixed', 'm2', 'hour', 'meter', 'km'));
create index if not exists services_category_id_idx on public.services (category_id);

-- ───────────────────────── Provider tariffs ─────────────────────────
create table if not exists public.provider_services (
  id uuid primary key default gen_random_uuid(),
  provider_user_id uuid not null references auth.users(id) on delete cascade,
  service_id uuid not null references public.services(id) on delete cascade,
  price numeric(12,2) not null check (price >= 0),
  currency text not null default 'ARS' check (currency in ('ARS', 'USD', 'VES')),
  description text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (provider_user_id, service_id)
);
alter table public.provider_services add column if not exists description text;
create index if not exists provider_services_provider_user_id_idx on public.provider_services (provider_user_id);
create index if not exists provider_services_service_id_idx on public.provider_services (service_id);

-- ───────────────────────── Provider settings ─────────────────────────
-- Defaults are provisional; final rules will live on the legal page.
create table if not exists public.provider_settings (
  user_id uuid primary key references auth.users(id) on delete cascade,
  billing_model text not null default 'per_job' check (billing_model in ('per_job', 'monthly')),
  cancellation_window_hours int not null default 24 check (cancellation_window_hours between 0 and 720),
  customer_cancellation_penalty_pct int not null default 50 check (customer_cancellation_penalty_pct between 0 and 100),
  provider_cancellation_penalty_pct int not null default 50 check (provider_cancellation_penalty_pct between 0 and 100),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ───────────────────────── Credentials ─────────────────────────
create table if not exists public.provider_credentials (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  kind text not null check (kind in ('certification', 'reference', 'other')),
  title text not null,
  notes text,
  file_path text,
  verified boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists provider_credentials_user_id_idx on public.provider_credentials (user_id);

-- updated_at triggers
drop trigger if exists provider_services_set_updated_at on public.provider_services;
create trigger provider_services_set_updated_at
  before update on public.provider_services
  for each row execute function private.set_profile_updated_at();
drop trigger if exists provider_settings_set_updated_at on public.provider_settings;
create trigger provider_settings_set_updated_at
  before update on public.provider_settings
  for each row execute function private.set_profile_updated_at();

-- provider_listings.user_id / is_published are not granted to clients, so RLS policies
-- must not read them directly. This helper exposes only the publication test.
create or replace function private.has_published_provider_listing(provider_id uuid)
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
create index if not exists provider_listings_user_id_idx on public.provider_listings (user_id);

-- Remove policies from the earlier draft (different names) so none are duplicated.
drop policy if exists provider_services_read on public.provider_services;
drop policy if exists provider_services_insert on public.provider_services;
drop policy if exists provider_services_update on public.provider_services;
drop policy if exists provider_services_delete on public.provider_services;
drop policy if exists provider_settings_read on public.provider_settings;
drop policy if exists provider_settings_insert on public.provider_settings;
drop policy if exists provider_settings_update on public.provider_settings;
drop policy if exists provider_credentials_read on public.provider_credentials;
drop policy if exists provider_credentials_insert on public.provider_credentials;
drop policy if exists provider_credentials_delete on public.provider_credentials;

-- ───────────────────────── RLS and grants ─────────────────────────
alter table public.service_categories enable row level security;
alter table public.services enable row level security;
alter table public.provider_services enable row level security;
alter table public.provider_settings enable row level security;
alter table public.provider_credentials enable row level security;

revoke all on table public.service_categories, public.services, public.provider_services,
  public.provider_settings, public.provider_credentials from anon, authenticated;

grant select on public.service_categories, public.services to anon, authenticated;
grant select, insert, update, delete on public.service_categories, public.services,
  public.provider_services, public.provider_settings, public.provider_credentials to service_role;

drop policy if exists service_categories_read on public.service_categories;
create policy service_categories_read on public.service_categories
  for select to anon, authenticated using (is_active = true);
drop policy if exists services_read on public.services;
create policy services_read on public.services
  for select to anon, authenticated using (is_active = true);

-- provider_services
grant select, delete on public.provider_services to authenticated;
grant insert (provider_user_id, service_id, price, currency, description, is_active)
  on public.provider_services to authenticated;
grant update (price, currency, description, is_active) on public.provider_services to authenticated;

drop policy if exists provider_services_owner_select on public.provider_services;
drop policy if exists provider_services_public_select on public.provider_services;
create policy provider_services_read on public.provider_services
  for select to authenticated
  using (
    (select auth.uid()) = provider_user_id
    or (
      is_active
      and private.has_published_provider_listing(provider_user_id)
    )
  );
drop policy if exists provider_services_owner_insert on public.provider_services;
create policy provider_services_owner_insert on public.provider_services
  for insert to authenticated with check ((select auth.uid()) = provider_user_id);
drop policy if exists provider_services_owner_update on public.provider_services;
create policy provider_services_owner_update on public.provider_services
  for update to authenticated
  using ((select auth.uid()) = provider_user_id)
  with check ((select auth.uid()) = provider_user_id);
drop policy if exists provider_services_owner_delete on public.provider_services;
create policy provider_services_owner_delete on public.provider_services
  for delete to authenticated using ((select auth.uid()) = provider_user_id);

-- provider_settings
grant select on public.provider_settings to authenticated;
grant insert (user_id, billing_model, cancellation_window_hours,
  customer_cancellation_penalty_pct, provider_cancellation_penalty_pct)
  on public.provider_settings to authenticated;
grant update (billing_model, cancellation_window_hours,
  customer_cancellation_penalty_pct, provider_cancellation_penalty_pct)
  on public.provider_settings to authenticated;

drop policy if exists provider_settings_owner_select on public.provider_settings;
drop policy if exists provider_settings_public_select on public.provider_settings;
create policy provider_settings_read on public.provider_settings
  for select to authenticated
  using (
    (select auth.uid()) = user_id
    or private.has_published_provider_listing(user_id)
  );
drop policy if exists provider_settings_owner_insert on public.provider_settings;
create policy provider_settings_owner_insert on public.provider_settings
  for insert to authenticated with check ((select auth.uid()) = user_id);
drop policy if exists provider_settings_owner_update on public.provider_settings;
create policy provider_settings_owner_update on public.provider_settings
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

-- provider_credentials (verified is service_role-only)
grant select, delete on public.provider_credentials to authenticated;
grant insert (user_id, kind, title, notes, file_path) on public.provider_credentials to authenticated;

drop policy if exists provider_credentials_owner_select on public.provider_credentials;
create policy provider_credentials_owner_select on public.provider_credentials
  for select to authenticated using ((select auth.uid()) = user_id);
drop policy if exists provider_credentials_owner_insert on public.provider_credentials;
create policy provider_credentials_owner_insert on public.provider_credentials
  for insert to authenticated with check (
    (select auth.uid()) = user_id
    and verified = false
    and (file_path is null or file_path like (select auth.uid())::text || '/%')
  );
drop policy if exists provider_credentials_owner_delete on public.provider_credentials;
create policy provider_credentials_owner_delete on public.provider_credentials
  for delete to authenticated using ((select auth.uid()) = user_id);

-- ───────────────────────── Seed: categories ─────────────────────────
insert into public.service_categories (slug, name, sort_order) values
  ('limpieza',     'Limpieza e higiene del hogar',  1),
  ('belleza',      'Belleza y cuidado personal',    2),
  ('reparaciones', 'Reparaciones menores del hogar', 3),
  ('mascotas',     'Cuidado de mascotas',           4)
on conflict (slug) do update set name = excluded.name, sort_order = excluded.sort_order, is_active = true;

-- Categories from an earlier draft that are not in the diagram: hide, do not delete.
update public.service_categories set is_active = false
where slug in ('electricidad-gas', 'aire-acondicionado', 'veterinaria', 'mudanzas');

-- ───────────────────────── Seed: services ─────────────────────────
-- (category, slug, name, subgroup, price_unit, requires_certification, allows_custom_description, sort)
insert into public.services (category_id, slug, name, subgroup, price_unit, requires_certification, allows_custom_description, sort_order)
select c.id, v.slug, v.name, v.subgroup, v.price_unit, v.cert, v.custom, v.sort_order
from (values
  -- Limpieza
  ('limpieza','limpieza-general','Limpieza general (sesión por día)',null,'m2',false,false,1),
  ('limpieza','limpieza-profunda-post-mudanza','Limpieza profunda post-mudanza','Limpieza profunda','m2',false,false,2),
  ('limpieza','limpieza-profunda-post-obra','Limpieza profunda post-obra','Limpieza profunda','m2',false,false,3),
  ('limpieza','limpieza-vidrios','Limpieza de vidrios',null,'m2',false,false,4),
  ('limpieza','limpieza-ecologica','Limpieza ecológica',null,'m2',false,false,5),
  ('limpieza','limpieza-alfombras-tapizados','Limpieza de alfombras y tapizados',null,'m2',false,false,6),
  -- Belleza
  ('belleza','manicure-pedicure-tradicional','Manicure y pedicure tradicional','Manicure y pedicure','fixed',false,false,1),
  ('belleza','manicure-pedicure-semipermanente','Manicure y pedicure semipermanente','Manicure y pedicure','fixed',false,false,2),
  ('belleza','manicure-pedicure-gel','Manicure y pedicure en gel','Manicure y pedicure','fixed',false,false,3),
  ('belleza','peluqueria-cabello-corto','Peluquería, secado y corte: cabello corto','Peluquería a domicilio','fixed',false,false,4),
  ('belleza','peluqueria-cabello-largo','Peluquería, secado y corte: cabello largo','Peluquería a domicilio','fixed',false,false,5),
  ('belleza','maquillaje-eventos','Maquillaje para eventos','Maquillaje y peinados','fixed',false,false,6),
  ('belleza','peinado-eventos','Peinado para eventos','Maquillaje y peinados','fixed',false,false,7),
  ('belleza','barberia-corte','Barbería a domicilio: corte','Barbería a domicilio','fixed',false,false,8),
  ('belleza','barberia-barba','Barbería a domicilio: barba','Barbería a domicilio','fixed',false,false,9),
  -- Reparaciones: muebles
  ('reparaciones','armado-mueble-pequeno','Armado de muebles: pequeño','Montaje y armado de muebles','fixed',false,false,1),
  ('reparaciones','armado-mueble-mediano','Armado de muebles: mediano','Montaje y armado de muebles','fixed',false,false,2),
  ('reparaciones','armado-mueble-grande','Armado de muebles: grande','Montaje y armado de muebles','fixed',false,false,3),
  ('reparaciones','montaje-mueble-pequeno','Montaje de muebles: pequeño','Montaje y armado de muebles','fixed',false,false,4),
  ('reparaciones','montaje-mueble-mediano','Montaje de muebles: mediano','Montaje y armado de muebles','fixed',false,false,5),
  ('reparaciones','montaje-mueble-grande','Montaje de muebles: grande','Montaje y armado de muebles','fixed',false,false,6),
  -- Reparaciones: pintura y cortinas
  ('reparaciones','pintura-basica','Pintura básica y retoques',null,'m2',false,false,7),
  ('reparaciones','instalacion-cortinas','Instalación de cortinas y accesorios',null,'meter',false,false,8),
  -- Reparaciones: eléctricas (certificación obligatoria)
  ('reparaciones','electrica-cambio-tomacorriente','Cambio de tomacorriente','Reparaciones eléctricas','fixed',true,false,9),
  ('reparaciones','electrica-cambio-interruptor','Cambio de interruptor de luz','Reparaciones eléctricas','fixed',true,false,10),
  ('reparaciones','electrica-punto-nuevo','Instalación de punto nuevo','Reparaciones eléctricas','fixed',true,false,11),
  ('reparaciones','electrica-cambio-termica','Cambio de térmica','Reparaciones eléctricas','fixed',true,false,12),
  ('reparaciones','electrica-montaje-lampara','Montaje de lámpara','Reparaciones eléctricas','fixed',true,false,13),
  -- Reparaciones: plomería
  ('reparaciones','plomeria-canio-flexible','Cambio de caño flexible','Plomería','fixed',false,false,14),
  ('reparaciones','plomeria-sifon','Cambio de sifón de lavamanos, bacha lavaplatos o batea','Plomería','fixed',false,false,15),
  ('reparaciones','plomeria-inodoro','Reparación de inodoro','Plomería','fixed',false,false,16),
  ('reparaciones','plomeria-griferia','Cambio de grifería','Plomería','fixed',false,false,17),
  ('reparaciones','plomeria-destapacion','Destapación por punto','Plomería','fixed',false,false,18),
  ('reparaciones','plomeria-otros','Plomería: otros','Plomería','fixed',false,true,19),
  -- Reparaciones: gasista (matrícula obligatoria)
  ('reparaciones','gas-termotanque-pequeno','Instalación de termotanque: pequeño','Gasista','fixed',true,false,20),
  ('reparaciones','gas-termotanque-mediano','Instalación de termotanque: mediano','Gasista','fixed',true,false,21),
  ('reparaciones','gas-termotanque-grande','Instalación de termotanque: grande','Gasista','fixed',true,false,22),
  ('reparaciones','gas-calefaccion-pequena','Instalación de calefacción: pequeña','Gasista','fixed',true,false,23),
  ('reparaciones','gas-calefaccion-mediana','Instalación de calefacción: mediana','Gasista','fixed',true,false,24),
  ('reparaciones','gas-calefaccion-grande','Instalación de calefacción: grande','Gasista','fixed',true,false,25),
  ('reparaciones','gas-revision-termotanque','Revisión y reparación de termotanque','Gasista','fixed',true,false,26),
  ('reparaciones','gas-revision-calefaccion','Revisión y reparación de calefacción','Gasista','fixed',true,false,27),
  ('reparaciones','gas-otros','Gasista: otros','Gasista','fixed',true,true,28),
  -- Reparaciones: cerrajería
  ('reparaciones','cerrajeria-apertura-puertas','Apertura de puertas y/o rejas en domicilio u oficina','Cerrajería','fixed',false,false,29),
  ('reparaciones','cerrajeria-apertura-auto','Apertura de auto (llaves adentro)','Cerrajería','fixed',false,false,30),
  ('reparaciones','cerrajeria-apertura-caja-fuerte','Apertura de caja fuerte','Cerrajería','fixed',false,false,31),
  ('reparaciones','cerrajeria-cambio-cerraduras','Cambio e instalación de cerraduras','Cerrajería','fixed',false,false,32),
  ('reparaciones','cerrajeria-duplicado-llaves','Duplicado de llaves','Cerrajería','fixed',false,false,33),
  ('reparaciones','cerrajeria-ajuste','Ajuste de puertas y cerraduras','Cerrajería','fixed',false,false,34),
  -- Mascotas
  ('mascotas','paseo-mascotas','Paseos y caminatas','Paseos','hour',false,false,1),
  ('mascotas','grooming-corte-pelo','Grooming a domicilio: corte de pelo','Grooming a domicilio','fixed',false,false,2),
  ('mascotas','grooming-bano','Grooming a domicilio: baño','Grooming a domicilio','fixed',false,false,3),
  ('mascotas','grooming-corte-unas','Grooming a domicilio: corte de uñas','Grooming a domicilio','fixed',false,false,4),
  ('mascotas','vet-consulta','Veterinario a domicilio: consulta','Veterinario a domicilio','fixed',true,false,5),
  ('mascotas','vet-vacuna','Veterinario a domicilio: vacuna','Veterinario a domicilio','fixed',true,false,6),
  ('mascotas','vet-desparasitacion','Veterinario a domicilio: desparasitación','Veterinario a domicilio','fixed',true,false,7),
  ('mascotas','vet-otro','Veterinario a domicilio: otro','Veterinario a domicilio','fixed',true,true,8),
  ('mascotas','pet-taxi','Pet taxi',null,'km',false,false,9)
) as v(category_slug, slug, name, subgroup, price_unit, cert, custom, sort_order)
join public.service_categories c on c.slug = v.category_slug
on conflict (slug) do update set
  category_id = excluded.category_id,
  name = excluded.name,
  subgroup = excluded.subgroup,
  price_unit = excluded.price_unit,
  requires_certification = excluded.requires_certification,
  allows_custom_description = excluded.allows_custom_description,
  sort_order = excluded.sort_order,
  is_active = true;
