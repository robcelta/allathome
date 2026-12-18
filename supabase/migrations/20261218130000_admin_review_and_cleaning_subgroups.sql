-- 1) Cleaning services get real subgroups (4 of 6 had none).
update public.services set subgroup = 'Limpieza del hogar'
  where slug in ('limpieza-general', 'limpieza-ecologica') and subgroup is null;
update public.services set subgroup = 'Limpieza especializada'
  where slug in ('limpieza-vidrios', 'limpieza-alfombras-tapizados') and subgroup is null;

-- 2) Admins who can review provider applications.
create table if not exists public.app_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.app_admins enable row level security;
revoke all on table public.app_admins from anon, authenticated;
grant select, insert, update, delete on table public.app_admins to service_role;

create or replace function private.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (select 1 from public.app_admins a where a.user_id = (select auth.uid()));
$function$;
revoke all on function private.is_admin() from public, anon, authenticated;
grant execute on function private.is_admin() to authenticated;

create or replace function public.admin_list_provider_applications()
returns table (
  id uuid, created_at timestamptz, full_name text, email text, phone text,
  service text, experience_years text, city text, country text, id_number text,
  id_document_path text, status text, has_account boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $function$
begin
  if not private.is_admin() then
    raise exception 'not_admin' using errcode = 'P0001';
  end if;
  return query
    select a.id, a.created_at, a.full_name, a.email, a.phone, a.service, a.experience_years,
           a.city, a.country, a.id_number, a.id_document_path, a.status, a.user_id is not null
    from public.provider_applications a
    order by (a.status = 'pending') desc, a.created_at desc;
end;
$function$;
revoke all on function public.admin_list_provider_applications() from public, anon;
grant execute on function public.admin_list_provider_applications() to authenticated;

create or replace function public.admin_review_provider_application(p_id uuid, p_status text)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
  app public.provider_applications%rowtype;
begin
  if not private.is_admin() then
    raise exception 'not_admin' using errcode = 'P0001';
  end if;
  if p_status not in ('approved', 'rejected') then
    raise exception 'invalid_status' using errcode = 'P0001';
  end if;
  select * into app from public.provider_applications where id = p_id for update;
  if not found then
    raise exception 'application_not_found' using errcode = 'P0001';
  end if;
  -- Without an account the provider could never receive requests.
  if p_status = 'approved' and app.user_id is null then
    raise exception 'application_without_account' using errcode = 'P0001';
  end if;
  update public.provider_applications set status = p_status where id = p_id;
  return p_status;
end;
$function$;
revoke all on function public.admin_review_provider_application(uuid, text) from public, anon;
grant execute on function public.admin_review_provider_application(uuid, text) to authenticated;

-- Admins may open provider documents (signed URLs) to review applications.
drop policy if exists provider_documents_select_admin on storage.objects;
create policy provider_documents_select_admin on storage.objects
  for select to authenticated
  using (bucket_id = 'provider-documents' and private.is_admin());
