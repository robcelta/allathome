-- Email notifications for requests and chat. Triggers enqueue rows in an outbox and poke the
-- `send-notification` Edge Function (same Vault secret pattern as the provider webhook).
-- The outbox makes sends retryable: the function can sweep unsent rows.

create table if not exists public.notification_outbox (
  id uuid primary key default gen_random_uuid(),
  event text not null check (event in (
    'request_created', 'request_accepted', 'request_rejected', 'request_completed',
    'request_cancelled', 'provider_no_show', 'new_message'
  )),
  recipient_id uuid not null references auth.users(id) on delete cascade,
  payload jsonb not null default '{}'::jsonb,
  dedupe_key text,
  attempts int not null default 0,
  last_error text,
  created_at timestamptz not null default now(),
  sent_at timestamptz
);
create index if not exists notification_outbox_pending_idx on public.notification_outbox (created_at) where sent_at is null;
create index if not exists notification_outbox_recipient_idx on public.notification_outbox (recipient_id, dedupe_key, created_at desc);

alter table public.notification_outbox enable row level security;
revoke all on public.notification_outbox from anon, authenticated;
grant select, insert, update, delete on public.notification_outbox to service_role;
-- No policies on purpose: only service_role (Edge Function) and SECURITY DEFINER triggers touch it.

-- Enqueue + async poke. Never lets a notification problem fail the business transaction.
create or replace function private.enqueue_notification(
  p_event text,
  p_recipient uuid,
  p_payload jsonb,
  p_dedupe_key text default null,
  p_throttle interval default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  new_id uuid;
  webhook_secret text;
begin
  if p_recipient is null then return; end if;

  if p_dedupe_key is not null and p_throttle is not null and exists (
    select 1 from public.notification_outbox o
    where o.recipient_id = p_recipient
      and o.dedupe_key = p_dedupe_key
      and o.created_at > now() - p_throttle
  ) then
    return;
  end if;

  insert into public.notification_outbox (event, recipient_id, payload, dedupe_key)
  values (p_event, p_recipient, p_payload, p_dedupe_key)
  returning id into new_id;

  begin
    select decrypted_secret into webhook_secret
      from vault.decrypted_secrets
      where name = 'aah-provider-webhook-secret'
      limit 1;
    if webhook_secret is not null then
      perform net.http_post(
        url := 'https://xwkkbxqikawsscwfotll.supabase.co/functions/v1/send-notification',
        headers := jsonb_build_object(
          'Content-Type', 'application/json',
          'x-aah-webhook-secret', webhook_secret
        ),
        body := jsonb_build_object('source', 'notification', 'id', new_id),
        timeout_milliseconds := 5000
      );
    end if;
  exception when others then
    -- The outbox row stays pending; a later sweep delivers it.
    null;
  end;
end;
$function$;
revoke all on function private.enqueue_notification(text, uuid, jsonb, text, interval) from public, anon, authenticated;

-- Requests: created / status changes.
create or replace function private.notify_service_request_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  base jsonb := jsonb_build_object('request_id', new.id);
begin
  if tg_op = 'INSERT' then
    perform private.enqueue_notification('request_created', new.provider_user_id, base);
    return new;
  end if;

  if new.status is distinct from old.status then
    if new.status = 'accepted' then
      perform private.enqueue_notification('request_accepted', new.customer_id, base);
    elsif new.status = 'rejected' then
      perform private.enqueue_notification('request_rejected', new.customer_id, base);
    elsif new.status = 'completed' then
      perform private.enqueue_notification('request_completed', new.customer_id, base);
    elsif new.status = 'cancelled_by_customer' then
      perform private.enqueue_notification('request_cancelled', new.provider_user_id,
        base || jsonb_build_object('by', 'customer', 'penalty_pct', new.penalty_pct_applied));
    elsif new.status = 'cancelled_by_provider' then
      perform private.enqueue_notification('request_cancelled', new.customer_id,
        base || jsonb_build_object('by', 'provider', 'penalty_pct', new.penalty_pct_applied));
    elsif new.status = 'provider_no_show' then
      perform private.enqueue_notification('provider_no_show', new.provider_user_id,
        base || jsonb_build_object('penalty_pct', new.penalty_pct_applied));
    end if;
  end if;
  return new;
end;
$function$;
revoke all on function private.notify_service_request_change() from public, anon, authenticated;

drop trigger if exists service_requests_notify_insert on public.service_requests;
create trigger service_requests_notify_insert
  after insert on public.service_requests
  for each row execute function private.notify_service_request_change();
drop trigger if exists service_requests_notify_update on public.service_requests;
create trigger service_requests_notify_update
  after update of status on public.service_requests
  for each row execute function private.notify_service_request_change();

-- Chat: at most one email per recipient and conversation every 15 minutes. No message text in emails.
create or replace function private.notify_new_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  c public.conversations%rowtype;
  recipient uuid;
begin
  select * into c from public.conversations where id = new.conversation_id;
  if not found then return new; end if;
  recipient := case when new.sender_id = c.customer_id then c.provider_user_id else c.customer_id end;
  perform private.enqueue_notification(
    'new_message', recipient,
    jsonb_build_object('conversation_id', new.conversation_id, 'sender_id', new.sender_id),
    'msg:' || new.conversation_id::text, interval '15 minutes'
  );
  return new;
end;
$function$;
revoke all on function private.notify_new_message() from public, anon, authenticated;

drop trigger if exists messages_notify on public.messages;
create trigger messages_notify
  after insert on public.messages
  for each row execute function private.notify_new_message();
