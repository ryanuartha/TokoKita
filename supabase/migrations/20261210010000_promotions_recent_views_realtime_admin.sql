alter table public.profiles
  add column role text not null default 'customer'
  check (role in ('customer', 'admin'));

revoke update on public.profiles from authenticated;
grant update (full_name, phone, avatar_path) on public.profiles to authenticated;

create or replace function public.sync_profile_admin_role()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    update public.profiles
    set role = 'customer', updated_at = now()
    where id = old.user_id;
    return old;
  end if;

  update public.profiles
  set role = 'admin', updated_at = now()
  where id = new.user_id;
  return new;
end;
$$;

create trigger admin_users_sync_profile_role
after insert or delete on public.admin_users
for each row execute function public.sync_profile_admin_role();

update public.profiles p
set role = case when exists (
  select 1 from public.admin_users a where a.user_id = p.id
) then 'admin' else 'customer' end;

drop policy if exists profiles_admin_read on public.profiles;
create policy profiles_admin_read
  on public.profiles for select to authenticated
  using (public.is_app_admin());

grant insert, update, delete on public.products to authenticated;

create policy products_admin_manage
  on public.products for all to authenticated
  using (public.is_app_admin())
  with check (public.is_app_admin());

create table public.vouchers (
  code text primary key
    check (code = upper(trim(code)) and char_length(code) between 2 and 40),
  description text not null default '',
  discount_type text not null
    check (discount_type in ('fixed', 'percent', 'free_shipping')),
  discount_value integer not null default 0 check (discount_value >= 0),
  minimum_subtotal integer not null default 0 check (minimum_subtotal >= 0),
  maximum_discount integer check (maximum_discount is null or maximum_discount >= 0),
  applicable_payment_method text,
  active boolean not null default true,
  valid_from timestamptz,
  valid_until timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (
    (discount_type = 'free_shipping' and discount_value = 0)
    or (discount_type = 'fixed' and discount_value > 0)
    or (discount_type = 'percent' and discount_value between 1 and 100)
  ),
  check (valid_until is null or valid_from is null or valid_until > valid_from)
);

create trigger vouchers_set_updated_at
before update on public.vouchers
for each row execute function public.set_updated_at();

create table public.promotions (
  id text primary key
    check (id ~ '^[a-z0-9][a-z0-9_-]{1,63}$'),
  title text not null,
  tag text not null default '',
  headline text not null,
  subtitle text not null default '',
  badge text not null default '',
  cta text not null default 'Belanja sekarang',
  has_countdown boolean not null default false,
  voucher_code text references public.vouchers(code) on update cascade on delete set null,
  terms text not null default '',
  image_path text not null default '',
  style_key text not null default 'default',
  sort_order integer not null default 0,
  active boolean not null default true,
  starts_at timestamptz,
  ends_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (ends_at is null or starts_at is null or ends_at > starts_at)
);

create index promotions_active_order
  on public.promotions (sort_order, id)
  where active;

create trigger promotions_set_updated_at
before update on public.promotions
for each row execute function public.set_updated_at();

create table public.recently_viewed_products (
  user_id uuid not null references auth.users(id) on delete cascade,
  product_id text not null references public.products(id) on delete cascade,
  viewed_at timestamptz not null default now(),
  primary key (user_id, product_id)
);

create index recently_viewed_products_user_time
  on public.recently_viewed_products (user_id, viewed_at desc);

alter table public.vouchers enable row level security;
alter table public.promotions enable row level security;
alter table public.recently_viewed_products enable row level security;

grant select on public.vouchers, public.promotions to anon, authenticated;
grant insert, update, delete on public.vouchers, public.promotions to authenticated;
grant select, insert, update, delete
  on public.recently_viewed_products to authenticated;

create policy active_vouchers_are_public
  on public.vouchers for select to anon, authenticated
  using (
    active
    and (valid_from is null or valid_from <= now())
    and (valid_until is null or valid_until > now())
  );
create policy admins_manage_vouchers
  on public.vouchers for all to authenticated
  using (public.is_app_admin())
  with check (public.is_app_admin());

create policy active_promotions_are_public
  on public.promotions for select to anon, authenticated
  using (
    active
    and (starts_at is null or starts_at <= now())
    and (ends_at is null or ends_at > now())
  );
create policy admins_manage_promotions
  on public.promotions for all to authenticated
  using (public.is_app_admin())
  with check (public.is_app_admin());

create policy recent_products_are_own
  on public.recently_viewed_products for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create or replace function public.replace_recently_viewed_products(
  p_product_ids text[]
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
begin
  if v_user_id is null then
    raise exception 'Authentication required';
  end if;
  if coalesce(cardinality(p_product_ids), 0) > 20 then
    raise exception 'Too many recently viewed products';
  end if;
  if exists (
    select 1 from unnest(coalesce(p_product_ids, array[]::text[])) as item(id)
    group by item.id having count(*) > 1
  ) then
    raise exception 'Duplicate recently viewed product';
  end if;
  if exists (
    select 1
    from unnest(coalesce(p_product_ids, array[]::text[])) as item(id)
    left join public.products p on p.id = item.id
    where p.id is null
  ) then
    raise exception 'Unknown recently viewed product';
  end if;

  delete from public.recently_viewed_products
  where user_id = v_user_id
    and product_id <> all(coalesce(p_product_ids, array[]::text[]));

  insert into public.recently_viewed_products (user_id, product_id, viewed_at)
  select v_user_id, item.id, now() - ((item.position - 1) * interval '1 millisecond')
  from unnest(coalesce(p_product_ids, array[]::text[]))
       with ordinality as item(id, position)
  on conflict (user_id, product_id)
  do update set viewed_at = excluded.viewed_at;
end;
$$;

grant execute on function public.replace_recently_viewed_products(text[])
  to authenticated;

create or replace function public.create_pending_order(
  p_order_code text,
  p_payment_method text,
  p_voucher_code text,
  p_shipping_fee integer,
  p_discount_amount integer,
  p_shipping_address jsonb,
  p_items jsonb
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_order_id uuid;
  v_subtotal integer;
  v_expected_shipping integer;
  v_expected_discount integer := 0;
  v_voucher public.vouchers%rowtype;
  v_code text := case
    when upper(trim(coalesce(p_voucher_code, ''))) in ('', 'TANPA VOUCHER')
      then null
    else upper(trim(p_voucher_code))
  end;
  v_item record;
begin
  if v_user_id is null then
    raise exception 'Authentication required';
  end if;
  if coalesce(trim(p_order_code), '') = '' or length(p_order_code) > 50 then
    raise exception 'Invalid order code';
  end if;
  if p_payment_method is null or p_payment_method not in (
    'GoPay / QRIS',
    'Transfer Bank BCA',
    'Kartu Kredit / Debit',
    'COD (Bayar di Tempat)'
  ) then
    raise exception 'Unsupported payment method';
  end if;
  if p_shipping_fee is null or p_discount_amount is null
     or p_shipping_fee < 0 or p_discount_amount < 0 then
    raise exception 'Invalid order totals';
  end if;
  if jsonb_typeof(p_shipping_address) <> 'object'
     or coalesce(trim(p_shipping_address ->> 'name'), '') = ''
     or coalesce(trim(p_shipping_address ->> 'address'), '') = '' then
    raise exception 'A valid shipping address is required';
  end if;
  if jsonb_typeof(p_items) <> 'array'
     or jsonb_array_length(p_items) < 1
     or jsonb_array_length(p_items) > 50 then
    raise exception 'Invalid order items';
  end if;
  if exists (
    select 1
    from jsonb_to_recordset(p_items) as i(
      product_id text,
      quantity integer,
      selected_size text,
      selected_color text
    )
    where coalesce(i.product_id, '') = ''
       or i.quantity is null
       or i.quantity not between 1 and 99
  ) then
    raise exception 'Invalid order item';
  end if;

  select sum(p.price * i.quantity)::integer
    into v_subtotal
  from jsonb_to_recordset(p_items) as i(
    product_id text,
    quantity integer,
    selected_size text,
    selected_color text
  )
  join public.products p on p.id = i.product_id and p.is_active;

  if v_subtotal is null or (
    select count(*) from jsonb_to_recordset(p_items) as i(
      product_id text,
      quantity integer,
      selected_size text,
      selected_color text
    )
  ) <> (
    select count(*) from jsonb_to_recordset(p_items) as i(
      product_id text,
      quantity integer,
      selected_size text,
      selected_color text
    )
    join public.products p on p.id = i.product_id and p.is_active
  ) then
    raise exception 'One or more products are unavailable';
  end if;
  if exists (
    select 1
    from jsonb_to_recordset(p_items) as i(
      product_id text,
      quantity integer,
      selected_size text,
      selected_color text
    )
    join public.products p on p.id = i.product_id
    where (cardinality(p.available_sizes) > 0
           and coalesce(i.selected_size, '') <> all(p.available_sizes))
       or (cardinality(p.available_colors) > 0
           and coalesce(i.selected_color, '') <> all(p.available_colors))
  ) then
    raise exception 'A selected product variant is unavailable';
  end if;

  v_expected_shipping := 10000;
  if v_code is not null then
    select * into v_voucher
    from public.vouchers
    where code = v_code
      and active
      and (valid_from is null or valid_from <= now())
      and (valid_until is null or valid_until > now())
    for share;

    if not found then
      raise exception 'Voucher is invalid or expired';
    end if;
    if v_subtotal < v_voucher.minimum_subtotal then
      raise exception 'Minimum subtotal for this voucher is not met';
    end if;
    if v_voucher.applicable_payment_method is not null
       and v_voucher.applicable_payment_method <> p_payment_method then
      raise exception 'Voucher is not valid for this payment method';
    end if;

    if v_voucher.discount_type = 'free_shipping' then
      v_expected_shipping := 0;
    elsif v_voucher.discount_type = 'fixed' then
      v_expected_discount := v_voucher.discount_value;
    elsif v_voucher.discount_type = 'percent' then
      v_expected_discount := floor(
        v_subtotal * v_voucher.discount_value / 100.0
      )::integer;
    end if;

    if v_voucher.maximum_discount is not null then
      v_expected_discount := least(
        v_expected_discount, v_voucher.maximum_discount
      );
    end if;
    v_expected_discount := least(v_expected_discount, v_subtotal);
  end if;

  if p_shipping_fee <> v_expected_shipping then
    raise exception 'Shipping fee does not match the order';
  end if;
  if p_discount_amount <> v_expected_discount then
    raise exception 'Voucher discount does not match the order';
  end if;

  for v_item in
    select i.product_id, sum(i.quantity)::integer as quantity
    from jsonb_to_recordset(p_items) as i(
      product_id text,
      quantity integer,
      selected_size text,
      selected_color text
    )
    group by i.product_id
    order by i.product_id
  loop
    perform 1
    from public.products p
    where p.id = v_item.product_id and p.is_active and p.stock >= v_item.quantity
    for update;
    if not found then
      raise exception 'Insufficient stock for product %', v_item.product_id;
    end if;
  end loop;

  insert into public.orders (
    order_code, user_id, payment_method, voucher_code,
    subtotal, shipping_fee, discount_amount, total,
    shipping_address, expires_at, stock_reserved
  )
  values (
    p_order_code, v_user_id, p_payment_method, coalesce(v_code, ''),
    v_subtotal, v_expected_shipping, v_expected_discount,
    v_subtotal + v_expected_shipping - v_expected_discount,
    p_shipping_address,
    case when p_payment_method = 'COD (Bayar di Tempat)' then null
         else now() + interval '24 hours' end,
    p_payment_method <> 'COD (Bayar di Tempat)'
  )
  returning id into v_order_id;

  insert into public.order_items (
    order_id, product_id, product_name, image_path, unit_price,
    quantity, selected_size, selected_color
  )
  select v_order_id, p.id, p.name, p.image_path, p.price,
         i.quantity, coalesce(i.selected_size, ''), coalesce(i.selected_color, '')
  from jsonb_to_recordset(p_items) as i(
    product_id text,
    quantity integer,
    selected_size text,
    selected_color text
  )
  join public.products p on p.id = i.product_id and p.is_active;

  for v_item in
    select i.product_id, sum(i.quantity)::integer as quantity
    from jsonb_to_recordset(p_items) as i(
      product_id text,
      quantity integer,
      selected_size text,
      selected_color text
    )
    group by i.product_id
    order by i.product_id
  loop
    if p_payment_method <> 'COD (Bayar di Tempat)' then
      update public.products
      set stock = stock - v_item.quantity,
          updated_at = now()
      where id = v_item.product_id;
    end if;
  end loop;

  return v_order_id;
end;
$$;

grant execute on function public.create_pending_order(
  text, text, text, integer, integer, jsonb, jsonb
) to authenticated;

insert into public.vouchers (
  code, description, discount_type, discount_value, applicable_payment_method
)
values
  ('DISKON50', 'Potongan Rp15.000', 'fixed', 15000, null),
  ('BEBASONGKIR', 'Gratis ongkir', 'free_shipping', 0, null),
  ('FREEONGKIR50K', 'Gratis ongkir', 'free_shipping', 0, null),
  ('PROMOAKHIRTAHUN', 'Potongan Rp25.000', 'fixed', 25000, null),
  ('TOKOFLASH70', 'Potongan Rp25.000', 'fixed', 25000, null),
  ('PAYDAYGOPAY', 'Potongan Rp25.000 dengan GoPay / QRIS', 'fixed', 25000, 'GoPay / QRIS'),
  ('TECHFAIR0', 'Potongan Rp15.000', 'fixed', 15000, null),
  ('SUPERBRANDDEAL', 'Potongan Rp15.000', 'fixed', 15000, null)
on conflict (code) do nothing;

insert into public.promotions (
  id, title, tag, headline, subtitle, badge, cta, has_countdown,
  voucher_code, terms, image_path, style_key, sort_order
)
values
  ('promo_flash', '12.12 Big Sale', '12.12 BIG SALE', 'Hemat Rp25.000',
   'Promo pilihan untuk belanja hari ini', 'Hemat Rp25rb', 'Belanja sekarang',
   true, 'TOKOFLASH70',
   'Potongan Rp25.000 berlaku untuk satu transaksi tanpa minimum belanja.',
   'assets/images/1212-elektronik.svg', '12.12', 1),
  ('promo_ongkir', 'Gratis Ongkir', 'GRATIS ONGKIR', 'Gratis Ongkir',
   'Hadiah spesial • Ongkir Rp0', 'Ongkir Rp0', 'Klaim voucher',
   false, 'FREEONGKIR50K',
   'Voucher menghapus ongkir sebesar Rp10.000 pada pesanan ini.',
   'assets/images/natal-hadiah.svg', 'christmas', 2),
  ('promo_payday', 'Bonus Natal', 'NATAL • GOPAY & QRIS', 'Bonus Natal Rp25rb',
   'Hemat pakai GoPay atau QRIS', 'Hemat Rp25rb', 'Pakai voucher',
   false, 'PAYDAYGOPAY',
   'Potongan Rp25.000 berlaku saat memilih GoPay atau QRIS.',
   'assets/images/natal-aksesoris.svg', 'christmas', 3),
  ('promo_tech', 'Promo Gadget', 'TAHUN BARU • GADGET',
   'Hemat Rp15rb untuk Gadget', 'Promo Tahun Baru produk pilihan',
   'Hemat Rp15rb', 'Cek katalog', false, 'TECHFAIR0',
   'Potongan Rp15.000 berlaku untuk satu transaksi.',
   'assets/images/tahun-baru.svg', 'new_year', 4),
  ('promo_fashion', 'Koleksi Tahun Baru', 'SAMBUT 2027',
   'Gaya Baru • Hemat Rp15rb', 'Koleksi pilihan untuk Tahun Baru',
   'Hemat Rp15rb', 'Belanja sekarang', false, 'SUPERBRANDDEAL',
   'Potongan Rp15.000 berlaku untuk satu transaksi.',
   'assets/images/1212-pakaian.svg', 'new_year', 5)
on conflict (id) do nothing;

do $$
begin
  if exists (
    select 1 from pg_publication where pubname = 'supabase_realtime'
  ) then
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'support_conversations'
    ) then
      execute 'alter publication supabase_realtime add table public.support_conversations';
    end if;
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'support_messages'
    ) then
      execute 'alter publication supabase_realtime add table public.support_messages';
    end if;
  end if;
end;
$$;
