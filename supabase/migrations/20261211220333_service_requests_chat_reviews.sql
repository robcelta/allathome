-- Real service requests (with frozen price + cancellation policy), provider availability,
-- pre-contract chat with contact-info filtering, and reviews.
-- Depends on: profiles, provider_listings, services, provider_services, provider_settings,
-- private.set_profile_updated_at(), private.has_published_provider_listing().
-- Clients never UPDATE service_requests directly: state changes go through RPC functions.

-- ───────────────────────── service_requests ─────────────────────────
create table if not exists public.service_requests (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references auth.users(id) on delete cascade,
  provider_user_id uuid not null references auth.users(id) on delete cascade,
  service_id uuid not null references public.services(id) on delete restrict,
  -- Snapshots filled by trigger at insert time:
  service_name text not null,
  price numeric(12,2) not null,
  currency text not null,
  cancellation_window_hours int not null,
  customer_penalty_pct int not null,
  provider_penalty_pct int not null,
  -- Customer input:
  description text not null check (char_length(description) between 1 and 1000),
  city text,
  country text,
  address text,
  scheduled_at timestamptz not null,
  time_slot text not null check (time_slot in ('Mañana', 'Tarde', 'Noche')),
  -- Lifecycle:
  status text not null default 'pending' check (status in (
    'pending', 'accepted', 'rejected', 'completed',
    'cancelled_by_customer', 'cancelled_by_provider', 'provider_no_show'
  )),
  cancelled_at timestamptz,
  cancelled_by uuid references auth.users(id) on delete set null,
  penalty_pct_applied int check (penalty_pct_applied between 0 and 100),
  completed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (customer_id <> provider_user_id)
);
create index if not exists service_requests_customer_idx on public.service_requests (customer_id, created_at desc);
create index if not exists service_requests_provider_idx on public.service_requests (provider_user_id, created_at desc);
create index if not exists service_requests_service_idx on public.service_requests (service_id);

drop trigger if exists service_requests_set_updated_at on public.service_requests;
create trigger service_requests_set_updated_at
  before update on public.service_requests
  for each row execute function private.set_profile_updated_at();

-- Fills snapshots and validates the request. Runs before RLS WITH CHECK.
create or replace function private.prepare_service_request()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  offer record;
  cfg record;
begin
  if not private.has_published_provider_listing(new.provider_user_id) then
    raise exception 'provider_not_available' using errcode = 'P0001';
  end if;

  select s.name as service_name, ps.price, ps.currency
    into offer
    from public.provider_services ps
    join public.services s on s.id = ps.service_id
    where ps.provider_user_id = new.provider_user_id
      and ps.service_id = new.service_id
      and ps.is_active and s.is_active;
  if not found then
    raise exception 'service_not_offered' using errcode = 'P0001';
  end if;

  if new.scheduled_at <= now() then
    raise exception 'scheduled_in_past' using errcode = 'P0001';
  end if;

  select billing_model, cancellation_window_hours,
         customer_cancellation_penalty_pct, provider_cancellation_penalty_pct
    into cfg
    from public.provider_settings
    where user_id = new.provider_user_id;

  new.service_name := offer.service_name;
  new.price := offer.price;
  new.currency := offer.currency;
  new.cancellation_window_hours := coalesce(cfg.cancellation_window_hours, 24);
  new.customer_penalty_pct := coalesce(cfg.customer_cancellation_penalty_pct, 50);
  new.provider_penalty_pct := coalesce(cfg.provider_cancellation_penalty_pct, 50);
  new.status := 'pending';
  new.cancelled_at := null;
  new.cancelled_by := null;
  new.penalty_pct_applied := null;
  new.completed_at := null;
  return new;
end;
$function$;
revoke all on function private.prepare_service_request() from public, anon, authenticated;
drop trigger if exists service_requests_prepare on public.service_requests;
create trigger service_requests_prepare
  before insert on public.service_requests
  for each row execute function private.prepare_service_request();

alter table public.service_requests enable row level security;
revoke all on public.service_requests from anon, authenticated;
grant select on public.service_requests to authenticated;
grant insert (customer_id, provider_user_id, service_id, description, city, country, address, scheduled_at, time_slot)
  on public.service_requests to authenticated;
grant select, insert, update, delete on public.service_requests to service_role;

drop policy if exists service_requests_read on public.service_requests;
create policy service_requests_read on public.service_requests
  for select to authenticated
  using ((select auth.uid()) in (customer_id, provider_user_id));
drop policy if exists service_requests_insert on public.service_requests;
create policy service_requests_insert on public.service_requests
  for insert to authenticated
  with check ((select auth.uid()) = customer_id);

-- RPC: provider accepts or rejects a pending request.
create or replace function public.respond_to_service_request(p_request_id uuid, p_accept boolean)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
  new_status text := case when p_accept then 'accepted' else 'rejected' end;
begin
  update public.service_requests
    set status = new_status
    where id = p_request_id
      and provider_user_id = (select auth.uid())
      and status = 'pending';
  if not found then
    raise exception 'request_not_found_or_not_pending' using errcode = 'P0001';
  end if;
  return new_status;
end;
$function$;

-- RPC: either party cancels. Returns the penalty percentage applied (0 if none).
-- Penalty applies only to ACCEPTED requests cancelled inside the provider's window.
-- Money movement is out of scope here; penalty_pct_applied is the record for payments.
create or replace function public.cancel_service_request(p_request_id uuid)
returns int
language plpgsql
security definer
set search_path = ''
as $function$
declare
  r public.service_requests%rowtype;
  caller uuid := (select auth.uid());
  is_customer boolean;
  hours_left numeric;
  pct int := 0;
begin
  select * into r from public.service_requests where id = p_request_id for update;
  if not found or caller is null or caller not in (r.customer_id, r.provider_user_id) then
    raise exception 'request_not_found' using errcode = 'P0001';
  end if;
  if r.status not in ('pending', 'accepted') then
    raise exception 'request_not_cancellable' using errcode = 'P0001';
  end if;

  is_customer := caller = r.customer_id;
  hours_left := extract(epoch from (r.scheduled_at - now())) / 3600.0;
  if r.status = 'accepted' and hours_left < r.cancellation_window_hours then
    pct := case when is_customer then r.customer_penalty_pct else r.provider_penalty_pct end;
  end if;

  update public.service_requests
    set status = case when is_customer then 'cancelled_by_customer' else 'cancelled_by_provider' end,
        cancelled_at = now(),
        cancelled_by = caller,
        penalty_pct_applied = pct
    where id = p_request_id;
  return pct;
end;
$function$;

-- RPC: provider marks an accepted request as completed once its time has passed.
create or replace function public.complete_service_request(p_request_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
begin
  update public.service_requests
    set status = 'completed', completed_at = now()
    where id = p_request_id
      and provider_user_id = (select auth.uid())
      and status = 'accepted'
      and scheduled_at <= now();
  if not found then
    raise exception 'request_not_completable' using errcode = 'P0001';
  end if;
end;
$function$;

-- RPC: customer reports that the provider never showed up (1 hour grace after the scheduled time).
create or replace function public.report_provider_no_show(p_request_id uuid)
returns int
language plpgsql
security definer
set search_path = ''
as $function$
declare
  pct int;
begin
  update public.service_requests
    set status = 'provider_no_show',
        penalty_pct_applied = provider_penalty_pct,
        cancelled_at = now(),
        cancelled_by = customer_id
    where id = p_request_id
      and customer_id = (select auth.uid())
      and status = 'accepted'
      and scheduled_at + interval '1 hour' <= now()
    returning penalty_pct_applied into pct;
  if not found then
    raise exception 'request_not_reportable' using errcode = 'P0001';
  end if;
  return pct;
end;
$function$;

revoke all on function public.respond_to_service_request(uuid, boolean) from public, anon;
revoke all on function public.cancel_service_request(uuid) from public, anon;
revoke all on function public.complete_service_request(uuid) from public, anon;
revoke all on function public.report_provider_no_show(uuid) from public, anon;
grant execute on function public.respond_to_service_request(uuid, boolean) to authenticated;
grant execute on function public.cancel_service_request(uuid) to authenticated;
grant execute on function public.complete_service_request(uuid) to authenticated;
grant execute on function public.report_provider_no_show(uuid) to authenticated;

-- ───────────────────────── provider_availability ─────────────────────────
-- weekday: ISO, 1 = Monday … 7 = Sunday. Several windows per day are allowed.
create table if not exists public.provider_availability (
  id uuid primary key default gen_random_uuid(),
  provider_user_id uuid not null references auth.users(id) on delete cascade,
  weekday smallint not null check (weekday between 1 and 7),
  start_time time not null,
  end_time time not null,
  created_at timestamptz not null default now(),
  check (end_time > start_time),
  unique (provider_user_id, weekday, start_time)
);
create index if not exists provider_availability_provider_idx on public.provider_availability (provider_user_id);

alter table public.provider_availability enable row level security;
revoke all on public.provider_availability from anon, authenticated;
grant select, delete on public.provider_availability to authenticated;
grant insert (provider_user_id, weekday, start_time, end_time) on public.provider_availability to authenticated;
grant update (weekday, start_time, end_time) on public.provider_availability to authenticated;
grant select, insert, update, delete on public.provider_availability to service_role;

drop policy if exists provider_availability_read on public.provider_availability;
create policy provider_availability_read on public.provider_availability
  for select to authenticated
  using (
    (select auth.uid()) = provider_user_id
    or private.has_published_provider_listing(provider_user_id)
  );
drop policy if exists provider_availability_insert on public.provider_availability;
create policy provider_availability_insert on public.provider_availability
  for insert to authenticated with check ((select auth.uid()) = provider_user_id);
drop policy if exists provider_availability_update on public.provider_availability;
create policy provider_availability_update on public.provider_availability
  for update to authenticated
  using ((select auth.uid()) = provider_user_id)
  with check ((select auth.uid()) = provider_user_id);
drop policy if exists provider_availability_delete on public.provider_availability;
create policy provider_availability_delete on public.provider_availability
  for delete to authenticated using ((select auth.uid()) = provider_user_id);

-- ───────────────────────── chat ─────────────────────────
-- One conversation per (customer, provider). Customers open it from a provider's profile,
-- before or after contracting. Providers cannot start conversations.
create table if not exists public.conversations (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references auth.users(id) on delete cascade,
  provider_user_id uuid not null references auth.users(id) on delete cascade,
  last_message_at timestamptz,
  created_at timestamptz not null default now(),
  unique (customer_id, provider_user_id),
  check (customer_id <> provider_user_id)
);
create index if not exists conversations_provider_idx on public.conversations (provider_user_id);

create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  sender_id uuid not null references auth.users(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 2000),
  created_at timestamptz not null default now()
);
create index if not exists messages_conversation_idx on public.messages (conversation_id, created_at);
create index if not exists messages_sender_idx on public.messages (sender_id);

-- Blocks emails, links, phone numbers and social handles in chat messages.
-- Error message is always 'contact_info_blocked' so the UI can show a friendly text.
-- Coded numbers (e.g. "1a1b6") are intentionally not detected; evaluate with analytics later.
create or replace function private.reject_contact_info()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
  -- 7+ digits in a row (spaces, dots, dashes and parentheses allowed between them) = phone number.
  if new.body ~ '(\d[\s.()-]*){7,}'
     or new.body ~* '[a-z0-9._%+-]+\s*(@|\(at\)|\[at\]|\sarroba\s)\s*[a-z0-9.-]+\s*(\.|\(dot\)|\spunto\s)\s*[a-z]{2,}'
     or new.body ~* '(https?://|www\.)\S+'
     or new.body ~* '\m[a-z0-9-]+\.(com|net|org|io|app|me|ar|ve|co|es|ly)\M'
     or new.body ~* '\m(wa\.me|t\.me|ig\.me|whats\s?app|wasap|wsp|telegram|instagram|facebook|tiktok|snapchat)\M'
     or new.body ~* '(^|\s)@[a-z0-9_.]{3,}'
  then
    raise exception 'contact_info_blocked' using errcode = 'P0001',
      hint = 'No se pueden compartir correos, teléfonos, enlaces ni redes sociales en el chat.';
  end if;
  return new;
end;
$function$;
revoke all on function private.reject_contact_info() from public, anon, authenticated;
drop trigger if exists messages_reject_contact_info on public.messages;
create trigger messages_reject_contact_info
  before insert on public.messages
  for each row execute function private.reject_contact_info();

create or replace function private.touch_conversation()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  update public.conversations set last_message_at = new.created_at where id = new.conversation_id;
  return new;
end;
$function$;
revoke all on function private.touch_conversation() from public, anon, authenticated;
drop trigger if exists messages_touch_conversation on public.messages;
create trigger messages_touch_conversation
  after insert on public.messages
  for each row execute function private.touch_conversation();

alter table public.conversations enable row level security;
alter table public.messages enable row level security;
revoke all on public.conversations, public.messages from anon, authenticated;
grant select on public.conversations, public.messages to authenticated;
grant insert (customer_id, provider_user_id) on public.conversations to authenticated;
grant insert (conversation_id, sender_id, body) on public.messages to authenticated;
grant select, insert, update, delete on public.conversations, public.messages to service_role;

drop policy if exists conversations_read on public.conversations;
create policy conversations_read on public.conversations
  for select to authenticated
  using ((select auth.uid()) in (customer_id, provider_user_id));
drop policy if exists conversations_insert on public.conversations;
create policy conversations_insert on public.conversations
  for insert to authenticated
  with check (
    (select auth.uid()) = customer_id
    and private.has_published_provider_listing(provider_user_id)
  );

drop policy if exists messages_read on public.messages;
create policy messages_read on public.messages
  for select to authenticated
  using (
    exists (
      select 1 from public.conversations c
      where c.id = messages.conversation_id
        and (select auth.uid()) in (c.customer_id, c.provider_user_id)
    )
  );
drop policy if exists messages_insert on public.messages;
create policy messages_insert on public.messages
  for insert to authenticated
  with check (
    sender_id = (select auth.uid())
    and exists (
      select 1 from public.conversations c
      where c.id = messages.conversation_id
        and (select auth.uid()) in (c.customer_id, c.provider_user_id)
    )
  );

-- Retention helper (NOT scheduled here). Deletes messages of conversations idle for p_days.
-- Schedule it later with pg_cron once the retention policy is decided.
create or replace function private.purge_idle_conversations(p_days int default 90)
returns int
language plpgsql
security definer
set search_path = ''
as $function$
declare
  removed int;
begin
  delete from public.conversations
    where coalesce(last_message_at, created_at) < now() - make_interval(days => p_days);
  get diagnostics removed = row_count;
  return removed;
end;
$function$;
revoke all on function private.purge_idle_conversations(int) from public, anon, authenticated;

-- Realtime for new chat messages (RLS still applies to subscribers).
do $block$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1 from pg_publication_tables
       where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'messages'
     ) then
    alter publication supabase_realtime add table public.messages;
  end if;
end;
$block$;

-- ───────────────────────── reviews ─────────────────────────
create table if not exists public.reviews (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null unique references public.service_requests(id) on delete cascade,
  customer_id uuid not null references auth.users(id) on delete cascade,
  provider_user_id uuid not null references auth.users(id) on delete cascade,
  rating smallint not null check (rating between 1 and 5),
  punctuality smallint check (punctuality between 1 and 5),
  treatment smallint check (treatment between 1 and 5),
  comment text check (char_length(comment) <= 1000),
  created_at timestamptz not null default now()
);
create index if not exists reviews_provider_idx on public.reviews (provider_user_id, created_at desc);
create index if not exists reviews_customer_idx on public.reviews (customer_id);

-- Ties the review to a COMPLETED request owned by the caller; customer/provider come from the request.
create or replace function private.prepare_review()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  r record;
begin
  select customer_id, provider_user_id, status
    into r
    from public.service_requests
    where id = new.request_id;
  if not found or r.customer_id <> (select auth.uid()) or r.status <> 'completed' then
    raise exception 'request_not_reviewable' using errcode = 'P0001';
  end if;
  new.customer_id := r.customer_id;
  new.provider_user_id := r.provider_user_id;
  return new;
end;
$function$;
revoke all on function private.prepare_review() from public, anon, authenticated;
drop trigger if exists reviews_prepare on public.reviews;
create trigger reviews_prepare
  before insert on public.reviews
  for each row execute function private.prepare_review();

alter table public.reviews enable row level security;
revoke all on public.reviews from anon, authenticated;
grant select on public.reviews to authenticated;
grant insert (request_id, rating, punctuality, treatment, comment) on public.reviews to authenticated;
grant select, insert, update, delete on public.reviews to service_role;

drop policy if exists reviews_read on public.reviews;
create policy reviews_read on public.reviews
  for select to authenticated
  using (
    (select auth.uid()) in (customer_id, provider_user_id)
    or private.has_published_provider_listing(provider_user_id)
  );
drop policy if exists reviews_insert on public.reviews;
create policy reviews_insert on public.reviews
  for insert to authenticated
  with check ((select auth.uid()) = customer_id);

-- Rating summary per provider; security_invoker so RLS on reviews still applies.
create or replace view public.provider_rating_summary
with (security_invoker = true) as
  select provider_user_id,
         count(*)::int as review_count,
         round(avg(rating)::numeric, 2) as avg_rating,
         round(avg(punctuality)::numeric, 2) as avg_punctuality,
         round(avg(treatment)::numeric, 2) as avg_treatment
  from public.reviews
  group by provider_user_id;
revoke all on public.provider_rating_summary from anon, authenticated;
grant select on public.provider_rating_summary to authenticated;
grant select on public.provider_rating_summary to service_role;
