create policy review_images_admin_delete
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'review-images'
    and public.is_app_admin()
  );

create policy reviews_admin_delete
  on public.reviews for delete to authenticated
  using (public.is_app_admin());

grant delete on public.reviews to authenticated;

create table public.push_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  token text not null,
  platform text not null check (platform in ('android', 'ios', 'web')),
  enabled boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, token)
);

alter table public.push_tokens enable row level security;

grant select, insert, update, delete on public.push_tokens to authenticated;

create policy push_tokens_are_own
  on public.push_tokens for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create or replace function public.register_push_token(
  p_token text,
  p_platform text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := (select auth.uid());
begin
  if v_user_id is null then
    raise exception 'Authentication required';
  end if;
  if p_token is null or char_length(trim(p_token)) < 20 then
    raise exception 'Invalid push token';
  end if;
  if p_platform not in ('android', 'ios', 'web') then
    raise exception 'Invalid push platform';
  end if;
  insert into public.push_tokens (user_id, token, platform)
  values (v_user_id, trim(p_token), p_platform)
  on conflict (user_id, token) do update
  set enabled = true, updated_at = now();
end;
$$;

revoke execute on function public.register_push_token(text, text) from public, anon;
grant execute on function public.register_push_token(text, text) to authenticated;
