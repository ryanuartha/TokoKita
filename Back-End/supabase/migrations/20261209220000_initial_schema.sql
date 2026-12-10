create extension if not exists pgcrypto;

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  email text not null,
  full_name text not null default '',
  phone text not null default '',
  avatar_path text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.products (
  id text primary key,
  name text not null,
  category text not null,
  image_path text not null default '',
  description text not null default '',
  detail_description text not null default '',
  price integer not null check (price >= 0),
  original_price integer check (original_price is null or original_price >= price),
  rating numeric(2, 1) not null default 0 check (rating between 0 and 5),
  review_count integer not null default 0 check (review_count >= 0),
  sold_count integer not null default 0 check (sold_count >= 0),
  stock integer not null default 10 check (stock >= 0),
  badge text,
  available_sizes text[] not null default '{}',
  available_colors text[] not null default '{}',
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.addresses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  label text not null,
  recipient_name text not null,
  phone text not null,
  address text not null,
  latitude double precision,
  longitude double precision,
  is_primary boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check ((latitude is null) = (longitude is null))
);

create unique index addresses_one_primary_per_user
  on public.addresses (user_id)
  where is_primary;

create table public.favorites (
  user_id uuid not null references auth.users (id) on delete cascade,
  product_id text not null references public.products (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, product_id)
);

create table public.cart_items (
  user_id uuid not null references auth.users (id) on delete cascade,
  product_id text not null references public.products (id) on delete cascade,
  quantity integer not null check (quantity between 1 and 99),
  selected_size text not null default '',
  selected_color text not null default '',
  updated_at timestamptz not null default now(),
  primary key (user_id, product_id, selected_size, selected_color)
);

create table public.orders (
  id uuid primary key default gen_random_uuid(),
  order_code text not null unique,
  user_id uuid not null references auth.users (id) on delete restrict,
  status text not null default 'Belum Bayar',
  payment_method text not null,
  voucher_code text not null default '',
  subtotal integer not null check (subtotal >= 0),
  shipping_fee integer not null check (shipping_fee >= 0),
  discount_amount integer not null default 0 check (discount_amount >= 0),
  total integer not null check (total = subtotal + shipping_fee - discount_amount),
  shipping_address jsonb not null,
  tracking_number text,
  expires_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (jsonb_typeof(shipping_address) = 'object')
);

create index orders_user_created_at on public.orders (user_id, created_at desc);

create table public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders (id) on delete cascade,
  product_id text not null references public.products (id) on delete restrict,
  product_name text not null,
  image_path text not null default '',
  unit_price integer not null check (unit_price >= 0),
  quantity integer not null check (quantity between 1 and 99),
  selected_size text not null default '',
  selected_color text not null default '',
  created_at timestamptz not null default now()
);

create index order_items_order_id on public.order_items (order_id);

create table public.return_requests (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  reason text not null check (char_length(trim(reason)) between 10 and 1000),
  status text not null default 'Menunggu Tinjauan',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (order_id)
);

create table public.reviews (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders (id) on delete cascade,
  product_id text not null references public.products (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  rating integer not null check (rating between 1 and 5),
  comment text not null default '' check (char_length(comment) <= 500),
  created_at timestamptz not null default now(),
  unique (order_id, product_id)
);

create table public.admin_users (
  user_id uuid primary key references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);

create table public.support_conversations (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  status text not null default 'open' check (status in ('open', 'closed')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id)
);

create table public.support_messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null
    references public.support_conversations (id) on delete cascade,
  sender_id uuid not null references auth.users (id) on delete restrict,
  author_role text not null check (author_role in ('customer', 'admin')),
  body text not null check (char_length(trim(body)) between 1 and 1000),
  created_at timestamptz not null default now()
);

create index support_messages_conversation_created
  on public.support_messages (conversation_id, created_at);

create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, email, full_name)
  values (
    new.id,
    coalesce(new.email, ''),
    coalesce(new.raw_user_meta_data ->> 'full_name', '')
  )
  on conflict (id) do update
    set email = excluded.email;

  insert into public.support_conversations (user_id)
  values (new.id)
  on conflict (user_id) do nothing;
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

create or replace function public.is_app_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.admin_users where user_id = (select auth.uid())
  );
$$;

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
begin
  if v_user_id is null then
    raise exception 'Authentication required';
  end if;
  if p_shipping_fee < 0 or p_discount_amount < 0 then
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

  select sum(p.price * i.quantity)::integer
    into v_subtotal
  from jsonb_to_recordset(p_items) as i(
    product_id text,
    quantity integer,
    selected_size text,
    selected_color text
  )
  join public.products p on p.id = i.product_id and p.is_active
  where i.quantity between 1 and 99;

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
    where i.quantity between 1 and 99
  ) then
    raise exception 'One or more products are unavailable';
  end if;
  if p_discount_amount > v_subtotal then
    raise exception 'Discount exceeds subtotal';
  end if;

  insert into public.orders (
    order_code, user_id, payment_method, voucher_code,
    subtotal, shipping_fee, discount_amount, total,
    shipping_address, expires_at
  )
  values (
    p_order_code, v_user_id, p_payment_method, coalesce(p_voucher_code, ''),
    v_subtotal, p_shipping_fee, p_discount_amount,
    v_subtotal + p_shipping_fee - p_discount_amount,
    p_shipping_address,
    case when p_payment_method ilike '%COD%' then null
         else now() + interval '5 minutes' end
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

  return v_order_id;
end;
$$;

create or replace function public.complete_demo_order(p_order_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_order public.orders%rowtype;
  v_item record;
begin
  select * into v_order
  from public.orders
  where id = p_order_id and user_id = auth.uid()
  for update;
  if not found or v_order.status <> 'Belum Bayar' then
    raise exception 'Order is not payable';
  end if;
  if v_order.expires_at is not null and v_order.expires_at <= now() then
    raise exception 'Payment window expired';
  end if;

  for v_item in
    select product_id, sum(quantity)::integer as quantity
    from public.order_items
    where order_id = p_order_id
    group by product_id
    order by product_id
  loop
    update public.products
    set stock = stock - v_item.quantity,
        sold_count = sold_count + v_item.quantity,
        updated_at = now()
    where id = v_item.product_id and stock >= v_item.quantity;
    if not found then
      raise exception 'Insufficient stock for product %', v_item.product_id;
    end if;
  end loop;

  update public.orders
  set status = 'Dikemas', updated_at = now()
  where id = p_order_id;
end;
$$;

create or replace function public.request_order_return(
  p_order_id uuid,
  p_reason text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_request_id uuid;
begin
  if char_length(trim(p_reason)) not between 10 and 1000 then
    raise exception 'Return reason must contain 10 to 1000 characters';
  end if;
  if not exists (
    select 1 from public.orders
    where id = p_order_id
      and user_id = auth.uid()
      and status = 'Selesai'
      and created_at >= now() - interval '7 days'
  ) then
    raise exception 'Order is not eligible for return';
  end if;

  insert into public.return_requests (order_id, user_id, reason)
  values (p_order_id, auth.uid(), trim(p_reason))
  returning id into v_request_id;
  return v_request_id;
end;
$$;

create or replace function public.can_access_conversation(p_conversation_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.is_app_admin() or exists (
    select 1 from public.support_conversations
    where id = p_conversation_id and user_id = (select auth.uid())
  );
$$;

create trigger profiles_set_updated_at
  before update on public.profiles
  for each row execute function public.set_updated_at();
create trigger addresses_set_updated_at
  before update on public.addresses
  for each row execute function public.set_updated_at();
create trigger products_set_updated_at
  before update on public.products
  for each row execute function public.set_updated_at();
create trigger cart_items_set_updated_at
  before update on public.cart_items
  for each row execute function public.set_updated_at();
create trigger orders_set_updated_at
  before update on public.orders
  for each row execute function public.set_updated_at();
create trigger return_requests_set_updated_at
  before update on public.return_requests
  for each row execute function public.set_updated_at();
create trigger support_conversations_set_updated_at
  before update on public.support_conversations
  for each row execute function public.set_updated_at();

alter table public.profiles enable row level security;
alter table public.products enable row level security;
alter table public.addresses enable row level security;
alter table public.favorites enable row level security;
alter table public.cart_items enable row level security;
alter table public.orders enable row level security;
alter table public.order_items enable row level security;
alter table public.return_requests enable row level security;
alter table public.reviews enable row level security;
alter table public.admin_users enable row level security;
alter table public.support_conversations enable row level security;
alter table public.support_messages enable row level security;

grant select on public.products to anon, authenticated;
grant select, update on public.profiles to authenticated;
grant select, insert, update, delete on public.addresses to authenticated;
grant select, insert, delete on public.favorites to authenticated;
grant select, insert, update, delete on public.cart_items to authenticated;
grant select on public.orders, public.order_items to authenticated;
grant select on public.return_requests, public.reviews to authenticated;
grant insert on public.reviews to authenticated;
grant select, insert on public.support_conversations to authenticated;
grant select, insert on public.support_messages to authenticated;
grant execute on function public.create_pending_order(
  text, text, text, integer, integer, jsonb, jsonb
) to authenticated;
grant execute on function public.complete_demo_order(uuid) to authenticated;
grant execute on function public.request_order_return(uuid, text) to authenticated;

create policy products_are_publicly_readable
  on public.products for select to anon, authenticated using (is_active);
create policy profiles_are_own
  on public.profiles for select to authenticated using (id = (select auth.uid()));
create policy profiles_update_own
  on public.profiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));
create policy addresses_are_own
  on public.addresses for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy favorites_are_own
  on public.favorites for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy cart_items_are_own
  on public.cart_items for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy orders_are_own
  on public.orders for select to authenticated using (user_id = (select auth.uid()));
create policy order_items_are_own
  on public.order_items for select to authenticated
  using (exists (
    select 1 from public.orders
    where orders.id = order_items.order_id
      and orders.user_id = (select auth.uid())
  ));
create policy return_requests_are_own
  on public.return_requests for select to authenticated
  using (user_id = (select auth.uid()));
create policy reviews_are_public
  on public.reviews for select to anon, authenticated using (true);
create policy verified_reviews_only
  on public.reviews for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and exists (
      select 1 from public.orders
      where orders.id = reviews.order_id
        and orders.user_id = (select auth.uid())
        and orders.status = 'Selesai'
    )
    and exists (
      select 1 from public.order_items
      where order_items.order_id = reviews.order_id
        and order_items.product_id = reviews.product_id
    )
  );
create policy support_conversations_readable
  on public.support_conversations for select to authenticated
  using (user_id = (select auth.uid()) or public.is_app_admin());
create policy customers_create_own_conversation
  on public.support_conversations for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy admins_update_conversations
  on public.support_conversations for update to authenticated
  using (public.is_app_admin()) with check (public.is_app_admin());
create policy support_messages_readable
  on public.support_messages for select to authenticated
  using (public.can_access_conversation(conversation_id));
create policy support_messages_insertable
  on public.support_messages for insert to authenticated
  with check (
    sender_id = (select auth.uid())
    and public.can_access_conversation(conversation_id)
    and (
      (author_role = 'customer' and exists (
        select 1 from public.support_conversations
        where id = conversation_id and user_id = (select auth.uid())
      ))
      or (author_role = 'admin' and public.is_app_admin())
    )
  );
