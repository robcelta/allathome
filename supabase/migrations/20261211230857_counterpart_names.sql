-- Lets a user see the short display name ("Camila R.") of people they share a service
-- request or a conversation with. profiles stays readable only by its owner.
create or replace function public.get_counterpart_names(p_user_ids uuid[])
returns table (user_id uuid, display_name text)
language sql
stable
security definer
set search_path = ''
as $function$
  select p.id,
         coalesce(
           nullif(
             split_part(btrim(p.full_name), ' ', 1)
             || coalesce(' ' || left(nullif(split_part(btrim(p.full_name), ' ', 2), ''), 1) || '.', ''),
             ''
           ),
           'Usuario'
         )
  from public.profiles p
  where p.id = any (p_user_ids)
    and (select auth.uid()) is not null
    and p.id <> (select auth.uid())
    and (
      exists (
        select 1 from public.service_requests r
        where (r.customer_id = p.id and r.provider_user_id = (select auth.uid()))
           or (r.provider_user_id = p.id and r.customer_id = (select auth.uid()))
      )
      or exists (
        select 1 from public.conversations c
        where (c.customer_id = p.id and c.provider_user_id = (select auth.uid()))
           or (c.provider_user_id = p.id and c.customer_id = (select auth.uid()))
      )
    );
$function$;

revoke all on function public.get_counterpart_names(uuid[]) from public, anon;
grant execute on function public.get_counterpart_names(uuid[]) to authenticated;
