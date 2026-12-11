create table public.store_settings (
  id smallint primary key check (id = 1),
  store_name text not null default 'TokoKita',
  description text not null default '',
  contact_email text not null default '',
  contact_phone text not null default '',
  address text not null default '',
  postal_code text check (postal_code is null or postal_code ~ '^[0-9]{5}$'),
  operating_hours text not null default '',
  return_policy text not null default '',
  privacy_policy text not null default '',
  terms_of_service text not null default '',
  updated_at timestamptz not null default now()
);

insert into public.store_settings (
  id,
  store_name,
  description,
  contact_email,
  contact_phone,
  address,
  operating_hours,
  return_policy,
  privacy_policy,
  terms_of_service
)
values (
  1,
  'TokoKita',
  'Toko online untuk kebutuhan sehari-hari dengan pembayaran dan pengiriman terintegrasi.',
  '',
  '',
  '',
  'Senin–Sabtu, 08.00–17.00 WIB',
  'Retur dapat diajukan maksimal 7 hari setelah pesanan diterima. Produk harus dalam kondisi asli dan belum digunakan. Pengajuan akan ditinjau oleh toko sebelum disetujui.',
  'TokoKita menyimpan nama, email, nomor telepon, alamat, riwayat pesanan, dan data pendukung lain yang diperlukan untuk memproses transaksi. Data tidak dijual kepada pihak lain dan hanya digunakan untuk layanan toko, pembayaran, pengiriman, dukungan pelanggan, serta kewajiban pencatatan.',
  'Dengan membuat akun dan melakukan pembelian, pengguna menyetujui ketentuan transaksi, pembayaran, pengiriman, retur, serta penggunaan layanan TokoKita. Pengguna wajib memberikan data yang benar dan menjaga keamanan akun.'
)
on conflict (id) do nothing;

create table public.support_faqs (
  id uuid primary key default gen_random_uuid(),
  question text not null check (char_length(trim(question)) between 5 and 200),
  answer text not null check (char_length(trim(answer)) between 5 and 1000),
  sort_order integer not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

insert into public.support_faqs (question, answer, sort_order)
values
  (
    'Bagaimana cara melihat status pesanan?',
    'Buka Profil, pilih Riwayat Pesanan, lalu ketuk pesanan yang ingin dilihat.',
    1
  ),
  (
    'Metode pembayaran apa saja yang tersedia?',
    'Kamu bisa membayar dengan GoPay/QRIS, transfer BCA, kartu, atau COD. Pembayaran online diproses melalui Midtrans.',
    2
  ),
  (
    'Bagaimana cara mengajukan pengembalian barang?',
    'Buka rincian pesanan, lalu ajukan retur maksimal 7 hari setelah pesanan diterima. Pengajuan akan ditinjau oleh tim toko.',
    3
  ),
  (
    'Bagaimana mengetahui keaslian dan garansi produk?',
    'Cek keterangan pada halaman produk. Jika masih ada yang ingin ditanyakan, hubungi tim toko lewat chat bantuan.',
    4
  )
on conflict do nothing;

create table public.admin_audit_logs (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid not null references auth.users(id),
  action text not null check (char_length(action) between 2 and 100),
  entity_type text not null check (char_length(entity_type) between 2 and 100),
  entity_id text,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create table public.stock_history (
  id uuid primary key default gen_random_uuid(),
  product_id text not null references public.products(id) on delete cascade,
  variant_id uuid references public.product_variants(id) on delete set null,
  sku text,
  previous_stock integer not null,
  new_stock integer not null,
  reason text not null default 'Perubahan stok admin',
  actor_id uuid references auth.users(id),
  created_at timestamptz not null default now()
);

create table public.account_deletion_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  reason text not null check (char_length(trim(reason)) between 5 and 1000),
  status text not null default 'Menunggu Tinjauan'
    check (status in ('Menunggu Tinjauan', 'Diproses', 'Selesai', 'Ditolak')),
  admin_note text,
  created_at timestamptz not null default now(),
  processed_at timestamptz,
  processed_by uuid references auth.users(id)
);

create unique index account_deletion_requests_pending_user
  on public.account_deletion_requests (user_id)
  where status in ('Menunggu Tinjauan', 'Diproses');

alter table public.store_settings enable row level security;
alter table public.support_faqs enable row level security;
alter table public.admin_audit_logs enable row level security;
alter table public.stock_history enable row level security;
alter table public.account_deletion_requests enable row level security;

grant select on public.support_faqs to anon, authenticated;
grant all on public.store_settings, public.support_faqs to authenticated;
grant select, insert on public.admin_audit_logs to authenticated;
grant select on public.stock_history to authenticated;
grant select, insert on public.account_deletion_requests to authenticated;
grant update on public.account_deletion_requests to authenticated;

create policy store_settings_admin_manage
  on public.store_settings for all to authenticated
  using (public.is_app_admin())
  with check (public.is_app_admin());

create policy support_faqs_public_read
  on public.support_faqs for select to anon, authenticated
  using (is_active);

create policy support_faqs_admin_manage
  on public.support_faqs for all to authenticated
  using (public.is_app_admin())
  with check (public.is_app_admin());

create policy admin_audit_logs_admin_read
  on public.admin_audit_logs for select to authenticated
  using (public.is_app_admin());

create policy admin_audit_logs_admin_insert
  on public.admin_audit_logs for insert to authenticated
  with check (public.is_app_admin() and actor_id = (select auth.uid()));

create policy stock_history_admin_read
  on public.stock_history for select to authenticated
  using (public.is_app_admin());

create policy account_deletion_requests_own_read
  on public.account_deletion_requests for select to authenticated
  using (user_id = (select auth.uid()) or public.is_app_admin());

create policy account_deletion_requests_own_insert
  on public.account_deletion_requests for insert to authenticated
  with check (user_id = (select auth.uid()));

create policy account_deletion_requests_admin_update
  on public.account_deletion_requests for update to authenticated
  using (public.is_app_admin())
  with check (public.is_app_admin());

create or replace function public.record_stock_history()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if old.stock is distinct from new.stock then
    insert into public.stock_history (
      product_id,
      variant_id,
      sku,
      previous_stock,
      new_stock,
      actor_id
    )
    values (
      new.product_id,
      new.id,
      new.sku,
      old.stock,
      new.stock,
      (select auth.uid())
    );
  end if;
  return new;
end;
$$;

create trigger product_variants_record_stock_history
after update of stock on public.product_variants
for each row execute function public.record_stock_history();

create or replace function public.request_account_deletion(p_reason text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := (select auth.uid());
  v_request_id uuid;
begin
  if v_user_id is null then
    raise exception 'Authentication required';
  end if;
  if p_reason is null or char_length(trim(p_reason)) < 5 then
    raise exception 'Reason must contain at least 5 characters';
  end if;
  if exists (
    select 1
    from public.account_deletion_requests
    where user_id = v_user_id
      and status in ('Menunggu Tinjauan', 'Diproses')
  ) then
    raise exception 'A deletion request is already pending';
  end if;

  insert into public.account_deletion_requests (user_id, reason)
  values (v_user_id, trim(p_reason))
  returning id into v_request_id;
  return v_request_id;
end;
$$;

revoke execute on function public.request_account_deletion(text) from public, anon;
grant execute on function public.request_account_deletion(text) to authenticated;

create or replace function public.get_public_store_settings()
returns table (
  store_name text,
  description text,
  operating_hours text,
  return_policy text,
  privacy_policy text,
  terms_of_service text
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    s.store_name,
    s.description,
    s.operating_hours,
    s.return_policy,
    s.privacy_policy,
    s.terms_of_service
  from public.store_settings s
  where s.id = 1;
$$;

revoke execute on function public.get_public_store_settings() from public, anon;
grant execute on function public.get_public_store_settings() to anon, authenticated;

create or replace function public.get_single_vendor_dashboard()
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
        'revenue_today',
        coalesce((
          select sum(o.total)::bigint
          from public.orders o
          where o.payment_status = 'paid'
            and o.created_at >= current_date
        ), 0),
        'revenue_month',
        coalesce((
          select sum(o.total)::bigint
          from public.orders o
          where o.payment_status = 'paid'
            and o.created_at >= date_trunc('month', now())
        ), 0),
        'orders_today',
        (
          select count(*)::integer
          from public.orders o
          where o.created_at >= current_date
        ),
        'pending_orders',
        (
          select count(*)::integer
          from public.orders o
          where o.status in ('Menunggu Pembayaran', 'Diproses', 'Dikemas')
        ),
        'pending_returns',
        (
          select count(*)::integer
          from public.return_requests rr
          where rr.status = 'Menunggu Tinjauan'
        ),
        'pending_refunds',
        (
          select count(*)::integer
          from public.return_requests rr
          where rr.status = 'Disetujui (Menunggu Refund)'
        ),
        'low_stock',
        coalesce((
          select jsonb_agg(
            jsonb_build_object(
              'product_id', p.id,
              'product_name', p.name,
              'sku', pv.sku,
              'stock', pv.stock
            )
            order by pv.stock, p.name
          )
          from public.product_variants pv
          join public.products p on p.id = pv.product_id
          where pv.is_active and pv.stock <= 5
        ), '[]'::jsonb),
        'daily_revenue',
        coalesce((
          select jsonb_agg(
            jsonb_build_object(
              'date', days.day,
              'revenue', coalesce(revenue_summary.revenue, 0)
            )
            order by days.day
          )
          from (
            select
              generate_series(
                current_date - interval '6 days',
                current_date,
                interval '1 day'
              )::date as day
          ) days
          left join (
            select o.created_at::date as day,
              sum(o.total)::bigint as revenue
            from public.orders o
            where o.payment_status = 'paid'
              and o.created_at >= current_date - interval '6 days'
            group by o.created_at::date
          ) revenue_summary using (day)
        ), '[]'::jsonb)
      )
  end;
$$;

revoke execute on function public.get_single_vendor_dashboard() from public, anon;
grant execute on function public.get_single_vendor_dashboard() to authenticated;
