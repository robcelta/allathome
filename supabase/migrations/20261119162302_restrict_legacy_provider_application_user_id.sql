-- Legacy anonymous applications remain available to the published Webstudio form,
-- but anonymous requests cannot attach an application to an authenticated user.
drop policy if exists "anon can submit applications" on public.provider_applications;
create policy "anon can submit applications"
  on public.provider_applications for insert to anon
  with check (user_id is null);
