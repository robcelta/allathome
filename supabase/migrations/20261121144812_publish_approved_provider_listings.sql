-- Keep legacy anonymous application intake, but prevent self-publishing or
-- user_id forgery through the public form.
drop policy if exists "anon can submit applications" on public.provider_applications;
create policy "anon can submit applications"
  on public.provider_applications for insert to anon
  with check (
    user_id is null
    and accepted_terms = true
    and status = 'pending'
    and hubspot_contact_id is null
    and hubspot_synced_at is null
    and (hubspot_sync_status is null or hubspot_sync_status = 'pending')
    and hubspot_sync_error is null
  );

-- Only reviewed provider applications are exposed to the authenticated catalog.
create table if not exists public.provider_listings (
  application_id uuid primary key references public.provider_applications(id) on delete cascade,
  user_id uuid references auth.users(id) on delete cascade,
  display_name text not null,
  service text not null,
  city text,
  country text,
  experience_years text,
  availability text[] not null default '{}',
  is_published boolean not null default true,
  published_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.provider_listings enable row level security;
revoke all on table public.provider_listings from anon, authenticated;
grant select (application_id, display_name, service, city, country, experience_years, availability, published_at)
  on table public.provider_listings to authenticated;
grant select, insert, update, delete on table public.provider_listings to service_role;

drop policy if exists provider_listings_read_published on public.provider_listings;
create policy provider_listings_read_published
  on public.provider_listings for select to authenticated
  using (is_published = true);

create index if not exists provider_listings_service_city_idx
  on public.provider_listings (service, city)
  where is_published = true;

create or replace function private.sync_approved_provider_listing()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if new.status = 'approved' then
    insert into public.provider_listings (
      application_id, user_id, display_name, service, city, country,
      experience_years, availability, is_published, published_at, updated_at
    ) values (
      new.id, new.user_id, new.full_name, new.service, new.city, new.country,
      new.experience_years, coalesce(new.availability, '{}'), true, now(), now()
    )
    on conflict (application_id) do update set
      user_id = excluded.user_id,
      display_name = excluded.display_name,
      service = excluded.service,
      city = excluded.city,
      country = excluded.country,
      experience_years = excluded.experience_years,
      availability = excluded.availability,
      is_published = true,
      updated_at = now();
  else
    update public.provider_listings
      set is_published = false, updated_at = now()
      where application_id = new.id;
  end if;
  return new;
end;
$function$;

revoke all on function private.sync_approved_provider_listing() from public, anon, authenticated;
drop trigger if exists sync_approved_provider_listing on public.provider_applications;
create trigger sync_approved_provider_listing
  after insert or update of status, full_name, service, city, country, experience_years, availability
  on public.provider_applications
  for each row execute function private.sync_approved_provider_listing();

insert into public.provider_listings (
  application_id, user_id, display_name, service, city, country,
  experience_years, availability, is_published
)
select id, user_id, full_name, service, city, country,
       experience_years, coalesce(availability, '{}'), true
from public.provider_applications
where status = 'approved'
on conflict (application_id) do update set
  user_id = excluded.user_id,
  display_name = excluded.display_name,
  service = excluded.service,
  city = excluded.city,
  country = excluded.country,
  experience_years = excluded.experience_years,
  availability = excluded.availability,
  is_published = true,
  updated_at = now();
