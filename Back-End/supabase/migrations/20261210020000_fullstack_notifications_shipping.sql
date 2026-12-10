create table public.categories (
  name text primary key check (char_length(trim(name)) between 1 and 80),
  sort_order integer not null default 0,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

insert into public.categories (name)
select distinct trim(category)
from public.products
where trim(category) <> ''
on conflict (name) do nothing;

alter table public.products
  add column weight_grams integer not null default 500
    check (weight_grams between 1 and 100000),
  add constraint products_category_fkey
    foreign key (category) references public.categories(name)
    on update cascade on delete restrict;

create trigger categories_set_updated_at
before update on public.categories
for each row execute function public.set_updated_at();

alter table public.addresses
  add column postal_code text not null default ''
    check (postal_code = '' or postal_code ~ '^[0-9]{5}$');

alter table public.vouchers
  add column max_redemptions integer
    check (max_redemptions is null or max_redemptions >= 1),
  add column redemption_count integer not null default 0
    check (redemption_count >= 0),
  add column reserved_redemptions integer not null default 0
    check (reserved_redemptions >= 0);

create table public.shipping_quotes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  provider text not null check (provider = 'biteship'),
  provider_quote_id text not null,
  courier_code text not null,
  courier_name text not null,
  service_code text not null,
  service_name text not null,
  shipping_fee integer not null check (shipping_fee >= 0),
  destination_postal_code text not null
    check (destination_postal_code ~ '^[0-9]{5}$'),
  items jsonb not null check (jsonb_typeof(items) = 'array'),
  provider_payload jsonb not null default '{}'::jsonb,
  expires_at timestamptz not null,
  used_at timestamptz,
  order_id uuid unique references public.orders(id) on delete set null,
  created_at timestamptz not null default now(),
  check (order_id is null or used_at is not null)
);

create index shipping_quotes_user_expiry
  on public.shipping_quotes (user_id, expires_at desc)
  where used_at is null;

alter table public.orders
  add column shipping_quote_id uuid references public.shipping_quotes(id),
  add column shipping_provider text,
  add column shipping_service text,
  add column tracking_url text;

create table public.voucher_redemptions (
  id uuid primary key default gen_random_uuid(),
  voucher_code text not null references public.vouchers(code) on update cascade,
  order_id uuid not null unique references public.orders(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'reserved'
    check (status in ('reserved', 'redeemed', 'released')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index voucher_redemptions_user_created
  on public.voucher_redemptions (user_id, created_at desc);

create trigger voucher_redemptions_set_updated_at
before update on public.voucher_redemptions
for each row execute function public.set_updated_at();

create table public.order_status_history (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  status text not null,
  payment_status text not null,
  description text not null default '',
  changed_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create index order_status_history_order_created
  on public.order_status_history (order_id, created_at desc);

create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  type text not null check (
    type in ('order', 'payment', 'promotion', 'chat', 'return')
  ),
  title text not null,
  body text not null,
  data jsonb not null default '{}'::jsonb,
  read_at timestamptz,
  created_at timestamptz not null default now()
);

create index notifications_user_unread
  on public.notifications (user_id, created_at desc)
  where read_at is null;

alter table public.support_messages
  add column message_type text not null default 'text'
    check (message_type in ('text', 'product_card')),
  add column product_id text references public.products(id) on delete set null,
  add column read_at timestamptz,
  add constraint support_messages_product_card_check
    check (
      (message_type = 'text' and product_id is null)
      or (message_type = 'product_card' and product_id is not null)
    );

alter table public.categories enable row level security;
alter table public.shipping_quotes enable row level security;
alter table public.voucher_redemptions enable row level security;
alter table public.order_status_history enable row level security;
alter table public.notifications enable row level security;

grant select on public.categories to anon, authenticated;
grant insert, update, delete on public.categories to authenticated;
grant select on public.order_status_history, public.notifications
  to authenticated;
grant update (read_at) on public.notifications to authenticated;

create policy active_categories_are_public
  on public.categories for select to anon, authenticated
  using (active);
create policy admins_manage_categories
  on public.categories for all to authenticated
  using (public.is_app_admin())
  with check (public.is_app_admin());
create policy users_read_own_order_status_history
  on public.order_status_history for select to authenticated
  using (
    exists (
      select 1 from public.orders o
      where o.id = order_status_history.order_id
        and (o.user_id = (select auth.uid()) or public.is_app_admin())
    )
  );
create policy users_read_own_notifications
  on public.notifications for select to authenticated
  using (user_id = (select auth.uid()));
create policy users_mark_own_notifications_read
  on public.notifications for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create or replace function public.record_order_events()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_description text;
begin
  if tg_op = 'INSERT' then
    insert into public.order_status_history (
      order_id, status, payment_status, description
    )
    values (
      new.id, new.status, new.payment_status, 'Pesanan dibuat'
    );
    insert into public.notifications (user_id, type, title, body, data)
    values (
      new.user_id,
      'order',
      'Pesanan diterima',
      'Pesanan #' || new.order_code || ' menunggu pembayaran.',
      jsonb_build_object(
        'order_id', new.id,
        'order_code', new.order_code,
        'status', new.status
      )
    );
    return new;
  end if;

  if new.status is distinct from old.status then
    v_description := case new.status
      when 'Dikemas' then 'Pesanan siap diproses'
      when 'Dikirim' then 'Pesanan telah dikirim'
      when 'Selesai' then 'Pesanan selesai'
      when 'Dibatalkan' then 'Pesanan dibatalkan'
      when 'Kedaluwarsa' then 'Waktu pembayaran berakhir'
      when 'Pembayaran Ditolak' then 'Pembayaran ditolak'
      when 'Pembayaran Gagal' then 'Pembayaran gagal'
      else 'Status pesanan diperbarui'
    end;
    insert into public.order_status_history (
      order_id, status, payment_status, description, changed_by
    )
    values (
      new.id, new.status, new.payment_status, v_description, auth.uid()
    );
    insert into public.notifications (user_id, type, title, body, data)
    values (
      new.user_id,
      'order',
      v_description,
      'Pesanan #' || new.order_code || ' kini berstatus ' || new.status || '.',
      jsonb_build_object(
        'order_id', new.id,
        'order_code', new.order_code,
        'status', new.status
      )
    );
    if new.status = 'Dikemas' then
      insert into public.notifications (user_id, type, title, body, data)
      select a.user_id, 'order', 'Pesanan perlu diproses',
        'Pesanan #' || new.order_code || ' telah dikonfirmasi.',
        jsonb_build_object('order_id', new.id, 'order_code', new.order_code)
      from public.admin_users a;
    end if;
  elsif new.payment_status is distinct from old.payment_status then
    v_description := case new.payment_status
      when 'paid' then 'Pembayaran berhasil'
      when 'failed' then 'Pembayaran gagal'
      when 'refunded' then 'Pembayaran dikembalikan'
      else 'Status pembayaran diperbarui'
    end;
    insert into public.order_status_history (
      order_id, status, payment_status, description, changed_by
    )
    values (
      new.id, new.status, new.payment_status, v_description, auth.uid()
    );
    if old.status = new.status then
      insert into public.notifications (user_id, type, title, body, data)
      values (
        new.user_id,
        'payment',
        v_description,
        'Pembayaran pesanan #' || new.order_code || ' ' || v_description || '.',
        jsonb_build_object(
          'order_id', new.id,
          'order_code', new.order_code,
          'payment_status', new.payment_status
        )
      );
    end if;
  end if;
  return new;
end;
$$;

create trigger orders_record_insert_event
after insert on public.orders
for each row execute function public.record_order_events();
create trigger orders_record_update_event
after update of status, payment_status on public.orders
for each row execute function public.record_order_events();

create or replace function public.sync_voucher_redemption()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_next_status text;
  v_voucher_code text;
begin
  if tg_op = 'INSERT' then
    return new;
  end if;

  if new.payment_status = 'paid' or new.status = 'Selesai' then
    v_next_status := 'redeemed';
  elsif new.status in (
    'Kedaluwarsa', 'Dibatalkan', 'Pembayaran Ditolak', 'Pembayaran Gagal'
  ) then
    v_next_status := 'released';
  else
    return new;
  end if;

  update public.voucher_redemptions
  set status = v_next_status
  where order_id = new.id
    and status = 'reserved'
  returning voucher_code into v_voucher_code;

  if v_voucher_code is not null then
    update public.vouchers
    set reserved_redemptions = greatest(0, reserved_redemptions - 1),
        redemption_count = redemption_count
          + case when v_next_status = 'redeemed' then 1 else 0 end,
        updated_at = now()
    where code = v_voucher_code;
  end if;
  return new;
end;
$$;

create trigger orders_sync_voucher_redemption
after update of status, payment_status on public.orders
for each row execute function public.sync_voucher_redemption();

create or replace function public.notify_return_request_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_order_code text;
begin
  select order_code into v_order_code
  from public.orders where id = new.order_id;
  if tg_op = 'INSERT' then
    insert into public.notifications (user_id, type, title, body, data)
    values (
      new.user_id,
      'return',
      'Pengajuan retur diterima',
      'Pengajuan retur pesanan #' || v_order_code || ' menunggu tinjauan.',
      jsonb_build_object('order_id', new.order_id, 'return_request_id', new.id)
    );
    insert into public.notifications (user_id, type, title, body, data)
    select a.user_id, 'return', 'Pengajuan retur baru',
      'Ada pengajuan retur untuk pesanan #' || v_order_code || '.',
      jsonb_build_object('order_id', new.order_id, 'return_request_id', new.id)
    from public.admin_users a;
  elsif new.status is distinct from old.status then
    insert into public.notifications (user_id, type, title, body, data)
    values (
      new.user_id,
      'return',
      'Status retur diperbarui',
      'Pengajuan retur pesanan #' || v_order_code || ': ' || new.status || '.',
      jsonb_build_object(
        'order_id', new.order_id,
        'return_request_id', new.id,
        'status', new.status
      )
    );
  end if;
  return new;
end;
$$;

create trigger return_requests_notify_insert
after insert on public.return_requests
for each row execute function public.notify_return_request_change();
create trigger return_requests_notify_update
after update of status on public.return_requests
for each row execute function public.notify_return_request_change();

create or replace function public.notify_promotion_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.active
     and (tg_op = 'INSERT' or (
       tg_op = 'UPDATE'
       and (
         not old.active
         or new.headline is distinct from old.headline
         or new.subtitle is distinct from old.subtitle
       )
     )) then
    insert into public.notifications (user_id, type, title, body, data)
    select p.id, 'promotion', new.headline, new.subtitle,
      jsonb_build_object('promotion_id', new.id, 'voucher_code', new.voucher_code)
    from public.profiles p
    where p.role = 'customer';
  end if;
  return new;
end;
$$;

create trigger promotions_notify_customers_insert
after insert on public.promotions
for each row execute function public.notify_promotion_change();
create trigger promotions_notify_customers_update
after update of active, headline, subtitle on public.promotions
for each row execute function public.notify_promotion_change();

create or replace function public.validate_support_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_owner_id uuid;
begin
  select user_id into v_owner_id
  from public.support_conversations
  where id = new.conversation_id;
  if not found then
    raise exception 'Conversation not found';
  end if;
  if coalesce(auth.role(), '') <> 'service_role' then
    if new.sender_id <> auth.uid() then
      raise exception 'Message sender does not match the current user';
    end if;
    if (new.author_role = 'admin' and not public.is_app_admin())
       or (new.author_role = 'customer' and v_owner_id <> auth.uid()) then
      raise exception 'Message author role is not permitted';
    end if;
  end if;
  return new;
end;
$$;

create trigger support_messages_validate_sender
before insert on public.support_messages
for each row execute function public.validate_support_message();

create or replace function public.notify_support_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_owner_id uuid;
  v_title text;
begin
  select user_id into v_owner_id
  from public.support_conversations
  where id = new.conversation_id;
  if new.author_role = 'customer' then
    insert into public.notifications (user_id, type, title, body, data)
    select a.user_id, 'chat', 'Pesan pelanggan baru',
      'Ada pesan baru di percakapan pelanggan.',
      jsonb_build_object('conversation_id', new.conversation_id)
    from public.admin_users a;
  else
    v_title := case when new.message_type = 'product_card'
      then 'Admin membagikan produk'
      else 'Balasan dari admin' end;
    insert into public.notifications (user_id, type, title, body, data)
    values (
      v_owner_id, 'chat', v_title, left(new.body, 180),
      jsonb_build_object('conversation_id', new.conversation_id)
    );
  end if;
  return new;
end;
$$;

create trigger support_messages_notify_recipient
after insert on public.support_messages
for each row execute function public.notify_support_message();

create or replace function public.mark_support_messages_read(
  p_conversation_id uuid
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_updated integer;
  v_role text;
begin
  if auth.uid() is null
     or not public.can_access_conversation(p_conversation_id) then
    raise exception 'Conversation access denied';
  end if;
  v_role := case when public.is_app_admin() then 'admin' else 'customer' end;
  update public.support_messages
  set read_at = now()
  where conversation_id = p_conversation_id
    and author_role <> v_role
    and read_at is null;
  get diagnostics v_updated = row_count;
  return v_updated;
end;
$$;

create or replace function public.send_product_card_message(
  p_conversation_id uuid,
  p_product_id text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_role text;
  v_owner_id uuid;
  v_product public.products%rowtype;
  v_message_id uuid;
begin
  if v_user_id is null
     or not public.can_access_conversation(p_conversation_id) then
    raise exception 'Conversation access denied';
  end if;
  v_role := case when public.is_app_admin() then 'admin' else 'customer' end;
  select user_id into v_owner_id
  from public.support_conversations where id = p_conversation_id;
  if v_role = 'customer' and v_owner_id <> v_user_id then
    raise exception 'Conversation access denied';
  end if;
  select * into v_product
  from public.products
  where id = p_product_id and is_active;
  if not found then
    raise exception 'Product is unavailable';
  end if;
  insert into public.support_messages (
    conversation_id, sender_id, author_role, body, message_type, product_id
  )
  values (
    p_conversation_id,
    v_user_id,
    v_role,
    v_product.name,
    'product_card',
    v_product.id
  )
  returning id into v_message_id;
  return v_message_id;
end;
$$;

create or replace function public.confirm_order_received(p_order_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'Authentication required';
  end if;
  update public.orders
  set status = 'Selesai',
      payment_status = case
        when payment_method = 'COD (Bayar di Tempat)' then 'paid'
        else payment_status
      end,
      updated_at = now()
  where id = p_order_id
    and user_id = auth.uid()
    and status = 'Dikirim';
  if not found then
    raise exception 'Only a shipped order can be confirmed';
  end if;
end;
$$;

create or replace function public.admin_update_order_fulfillment(
  p_order_id uuid,
  p_status text,
  p_carrier text default null,
  p_tracking_number text default null,
  p_tracking_url text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_status text;
  v_carrier text := nullif(trim(p_carrier), '');
  v_tracking_number text := nullif(trim(p_tracking_number), '');
  v_tracking_url text := nullif(trim(p_tracking_url), '');
begin
  if not public.is_app_admin() then
    raise exception 'Administrator access required';
  end if;
  if p_status is null or p_status not in ('Dikirim', 'Selesai') then
    raise exception 'Unsupported fulfillment status';
  end if;
  if p_status = 'Dikirim' and (
    v_carrier is null
    or v_tracking_number is null
    or length(v_carrier) > 80
    or length(v_tracking_number) > 120
    or (v_tracking_url is not null and (
      length(v_tracking_url) > 500
      or v_tracking_url !~ '^https://'
    ))
  ) then
    raise exception 'Valid carrier and tracking details are required';
  end if;

  select status into v_status
  from public.orders
  where id = p_order_id
  for update;
  if not found then
    raise exception 'Order not found';
  end if;
  if (v_status = 'Dikemas' and p_status <> 'Dikirim')
     or (v_status = 'Dikirim' and p_status <> 'Selesai')
     or v_status not in ('Dikemas', 'Dikirim') then
    raise exception 'Order fulfillment transition is not allowed';
  end if;

  update public.orders
  set status = p_status,
      carrier = coalesce(v_carrier, carrier),
      tracking_number = coalesce(v_tracking_number, tracking_number),
      tracking_url = coalesce(v_tracking_url, tracking_url),
      updated_at = now()
  where id = p_order_id;
end;
$$;

create or replace function public.create_pending_order(
  p_order_code text,
  p_payment_method text,
  p_voucher_code text,
  p_shipping_fee integer,
  p_discount_amount integer,
  p_shipping_address jsonb,
  p_items jsonb,
  p_shipping_quote_id uuid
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
  v_quote public.shipping_quotes%rowtype;
  v_code text := case
    when upper(trim(coalesce(p_voucher_code, ''))) in ('', 'TANPA VOUCHER')
      then null
    else upper(trim(p_voucher_code))
  end;
  v_item record;
  v_normalized_items jsonb;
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
  if p_shipping_address is null
     or jsonb_typeof(p_shipping_address) is distinct from 'object'
     or coalesce(trim(p_shipping_address ->> 'name'), '') = ''
     or coalesce(trim(p_shipping_address ->> 'address'), '') = ''
     or coalesce(p_shipping_address ->> 'postal_code', '') !~ '^[0-9]{5}$' then
    raise exception 'A valid shipping address with postal code is required';
  end if;
  if p_items is null or jsonb_typeof(p_items) is distinct from 'array' then
    raise exception 'Invalid order items';
  end if;
  if jsonb_array_length(p_items) < 1 or jsonb_array_length(p_items) > 50 then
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
  if exists (
    select 1
    from jsonb_to_recordset(p_items) as i(
      product_id text,
      quantity integer,
      selected_size text,
      selected_color text
    )
    group by i.product_id, coalesce(i.selected_size, ''),
      coalesce(i.selected_color, '')
    having count(*) > 1
  ) then
    raise exception 'Duplicate order item variant';
  end if;

  select jsonb_agg(
    jsonb_build_object(
      'product_id', i.product_id,
      'quantity', i.quantity,
      'selected_size', coalesce(i.selected_size, ''),
      'selected_color', coalesce(i.selected_color, '')
    )
    order by i.product_id, coalesce(i.selected_size, ''),
      coalesce(i.selected_color, '')
  )
  into v_normalized_items
  from jsonb_to_recordset(p_items) as i(
    product_id text,
    quantity integer,
    selected_size text,
    selected_color text
  );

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

  select * into v_quote
  from public.shipping_quotes
  where id = p_shipping_quote_id
    and user_id = v_user_id
    and used_at is null
    and expires_at > now()
  for update;
  if not found
     or v_quote.destination_postal_code
          <> p_shipping_address ->> 'postal_code'
     or v_quote.items <> v_normalized_items then
    raise exception 'Shipping quote is invalid, expired, or for another cart';
  end if;

  v_expected_shipping := v_quote.shipping_fee;
  if v_code is not null then
    select * into v_voucher
    from public.vouchers
    where code = v_code
      and active
      and (valid_from is null or valid_from <= now())
      and (valid_until is null or valid_until > now())
    for update;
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
    if v_voucher.max_redemptions is not null
       and v_voucher.redemption_count + v_voucher.reserved_redemptions
           >= v_voucher.max_redemptions then
      raise exception 'Voucher usage limit has been reached';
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
    raise exception 'Shipping fee does not match the selected quote';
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

  update public.shipping_quotes
  set used_at = now()
  where id = v_quote.id
    and used_at is null
    and expires_at > now();
  if not found then
    raise exception 'Shipping quote has already been used';
  end if;

  insert into public.orders (
    order_code, user_id, payment_method, voucher_code,
    subtotal, shipping_fee, discount_amount, total,
    shipping_address, expires_at, stock_reserved,
    shipping_quote_id, shipping_provider, carrier, shipping_service
  )
  values (
    p_order_code, v_user_id, p_payment_method, coalesce(v_code, ''),
    v_subtotal, v_expected_shipping, v_expected_discount,
    v_subtotal + v_expected_shipping - v_expected_discount,
    p_shipping_address,
    case when p_payment_method = 'COD (Bayar di Tempat)' then null
         else now() + interval '24 hours' end,
    p_payment_method <> 'COD (Bayar di Tempat)',
    v_quote.id, v_quote.provider, v_quote.courier_name, v_quote.service_name
  )
  returning id into v_order_id;

  update public.shipping_quotes
  set order_id = v_order_id
  where id = v_quote.id;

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

  if v_code is not null then
    update public.vouchers
    set reserved_redemptions = reserved_redemptions + 1,
        updated_at = now()
    where code = v_code;
    insert into public.voucher_redemptions (
      voucher_code, order_id, user_id
    )
    values (v_code, v_order_id, v_user_id);
  end if;
  return v_order_id;
end;
$$;

drop function public.create_pending_order(
  text, text, text, integer, integer, jsonb, jsonb
);
drop function public.admin_update_order_fulfillment(
  uuid, text, text, text
);
revoke execute on function public.admin_update_order_fulfillment(
  uuid, text, text, text, text
) from public, anon;
grant execute on function public.admin_update_order_fulfillment(
  uuid, text, text, text, text
) to authenticated;
revoke execute on function public.create_pending_order(
  text, text, text, integer, integer, jsonb, jsonb, uuid
) from public, anon;
grant execute on function public.create_pending_order(
  text, text, text, integer, integer, jsonb, jsonb, uuid
) to authenticated;
revoke execute on function public.mark_support_messages_read(uuid)
  from public, anon;
grant execute on function public.mark_support_messages_read(uuid)
  to authenticated;
revoke execute on function public.send_product_card_message(uuid, text)
  from public, anon;
grant execute on function public.send_product_card_message(uuid, text)
  to authenticated;
revoke execute on function public.confirm_order_received(uuid)
  from public, anon;
grant execute on function public.confirm_order_received(uuid)
  to authenticated;

do $$
declare
  v_table text;
begin
  if exists (
    select 1 from pg_publication where pubname = 'supabase_realtime'
  ) then
    foreach v_table in array array[
      'notifications',
      'products',
      'orders',
      'order_status_history',
      'cart_items',
      'favorites',
      'promotions',
      'vouchers',
      'recently_viewed_products',
      'reviews',
      'return_requests',
      'categories'
    ] loop
      if not exists (
        select 1 from pg_publication_tables
        where pubname = 'supabase_realtime'
          and schemaname = 'public'
          and tablename = v_table
      ) then
        execute format(
          'alter publication supabase_realtime add table public.%I',
          v_table
        );
      end if;
    end loop;
  end if;
end;
$$;
