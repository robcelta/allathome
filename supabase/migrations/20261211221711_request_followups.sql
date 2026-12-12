-- Follow-ups after service_requests_chat_reviews.

-- 1. Advisor: unindexed foreign key.
create index if not exists service_requests_cancelled_by_idx on public.service_requests (cancelled_by);

-- 2. Clients need the provider's auth user id to create requests and open chats.
--    provider_listings only exposes published rows to authenticated (existing policy).
grant select (user_id) on public.provider_listings to authenticated;
