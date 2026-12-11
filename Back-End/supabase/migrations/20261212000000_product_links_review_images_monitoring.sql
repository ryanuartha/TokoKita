alter table public.reviews
  add column image_paths text[] not null default '{}',
  add constraint reviews_image_paths_limit
    check (cardinality(image_paths) <= 3);

grant select (product_id, rating, comment, image_paths, created_at)
  on public.reviews to anon;

insert into storage.buckets (
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
values (
  'review-images',
  'review-images',
  true,
  5242880,
  array['image/jpeg', 'image/png', 'image/webp']::text[]
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

create policy review_images_public_read
  on storage.objects for select to anon, authenticated
  using (bucket_id = 'review-images');

create policy review_images_insert_own
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'review-images'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

create policy review_images_delete_own
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'review-images'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

create table public.app_error_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users(id) on delete set null,
  source text not null check (char_length(source) between 2 and 80),
  error_code text not null check (char_length(error_code) between 2 and 120),
  created_at timestamptz not null default now()
);

create index app_error_logs_created_at
  on public.app_error_logs (created_at desc);

alter table public.app_error_logs enable row level security;

grant insert on public.app_error_logs to authenticated;
grant select on public.app_error_logs to authenticated;

create policy app_error_logs_own_insert
  on public.app_error_logs for insert to authenticated
  with check (user_id = (select auth.uid()));

create policy app_error_logs_admin_read
  on public.app_error_logs for select to authenticated
  using (public.is_app_admin());

create or replace function public.report_app_error(
  p_source text,
  p_error_code text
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
  if p_source is null or char_length(trim(p_source)) < 2
     or p_error_code is null or char_length(trim(p_error_code)) < 2 then
    raise exception 'Invalid application error report';
  end if;
  insert into public.app_error_logs (user_id, source, error_code)
  values (v_user_id, left(trim(p_source), 80), left(trim(p_error_code), 120));
end;
$$;

revoke execute on function public.report_app_error(text, text) from public, anon;
grant execute on function public.report_app_error(text, text) to authenticated;

create or replace function public.get_operational_alerts()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when not public.is_app_admin() then
      jsonb_build_object('error', 'Administrator access required')
    else
      jsonb_build_object(
        'errors_last_hour',
        (
          select count(*)::integer
          from public.app_error_logs
          where created_at >= now() - interval '1 hour'
        ),
        'pending_orders',
        (
          select count(*)::integer
          from public.orders
          where status in ('Menunggu Pembayaran', 'Diproses', 'Dikemas')
        ),
        'pending_deletion_requests',
        (
          select count(*)::integer
          from public.account_deletion_requests
          where status in ('Menunggu Tinjauan', 'Diproses')
        )
      )
  end;
$$;

revoke execute on function public.get_operational_alerts() from public, anon;
grant execute on function public.get_operational_alerts() to authenticated;
