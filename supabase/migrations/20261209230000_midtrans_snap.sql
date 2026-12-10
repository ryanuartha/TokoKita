alter table public.orders
  add column stock_reserved boolean not null default false;

create table public.midtrans_payments (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null unique references public.orders (id) on delete cascade,
  order_code text not null unique,
  transaction_id text,
  snap_token text,
  redirect_url text,
  payment_type text,
  status text not null default 'pending',
  gross_amount integer not null check (gross_amount >= 0),
  last_notified_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create trigger midtrans_payments_set_updated_at
  before update on public.midtrans_payments
  for each row execute function public.set_updated_at();

alter table public.midtrans_payments enable row level security;
grant select on public.midtrans_payments to authenticated;
grant select, insert, update on public.midtrans_payments to service_role;

create policy midtrans_payments_are_own
  on public.midtrans_payments for select to authenticated
  using (exists (
    select 1 from public.orders
    where orders.id = midtrans_payments.order_id
      and orders.user_id = (select auth.uid())
  ));

drop function if exists public.complete_demo_order(uuid);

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
  v_expected_discount integer;
  v_item record;
begin
  if v_user_id is null then
    raise exception 'Authentication required';
  end if;
  if coalesce(trim(p_order_code), '') = '' or length(p_order_code) > 50 then
    raise exception 'Invalid order code';
  end if;
  if p_payment_method not in (
    'GoPay / QRIS',
    'Transfer Bank BCA',
    'Kartu Kredit / Debit',
    'COD (Bayar di Tempat)'
  ) then
    raise exception 'Unsupported payment method';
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

  v_expected_shipping := case
    when coalesce(p_voucher_code, '') in ('BEBASONGKIR', 'FREEONGKIR50K')
      then 0
    else 10000
  end;
  if p_shipping_fee <> v_expected_shipping then
    raise exception 'Shipping fee does not match the order';
  end if;

  v_expected_discount := case
    when coalesce(p_voucher_code, '') = 'DISKON50' then 15000
    when coalesce(p_voucher_code, '') in ('PROMOAKHIRTAHUN', 'TOKOFLASH70')
      then 25000
    when coalesce(p_voucher_code, '') = 'PAYDAYGOPAY'
      and p_payment_method = 'GoPay / QRIS' then 25000
    when coalesce(p_voucher_code, '') in ('TECHFAIR0', 'SUPERBRANDDEAL')
      then 15000
    else 0
  end;
  v_expected_discount := least(v_expected_discount, v_subtotal);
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
    p_order_code, v_user_id, p_payment_method, coalesce(p_voucher_code, ''),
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

create or replace function public.confirm_cod_order(p_order_id uuid)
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
  where id = p_order_id
    and user_id = (select auth.uid())
    and payment_method = 'COD (Bayar di Tempat)'
    and status = 'Belum Bayar'
  for update;
  if not found then
    raise exception 'COD order is not confirmable';
  end if;

  for v_item in
    select product_id, sum(quantity)::integer as quantity
    from public.order_items
    where order_id = p_order_id
    group by product_id
    order by product_id
  loop
    perform 1
    from public.products
    where id = v_item.product_id
      and is_active
      and stock >= v_item.quantity
    for update;
    if not found then
      raise exception 'Insufficient stock for product %', v_item.product_id;
    end if;
  end loop;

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
    where id = v_item.product_id;
  end loop;

  update public.orders
  set status = 'Dikemas',
      stock_reserved = false,
      updated_at = now()
  where id = p_order_id
    and user_id = (select auth.uid())
    and payment_method = 'COD (Bayar di Tempat)'
    and status = 'Belum Bayar';

  if not found then
    raise exception 'COD order is not confirmable';
  end if;

end;
$$;

create or replace function public.cancel_pending_cod_order(p_order_id uuid)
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
  where id = p_order_id
    and user_id = (select auth.uid())
    and payment_method = 'COD (Bayar di Tempat)'
    and status = 'Belum Bayar'
  for update;

  if not found then
    raise exception 'COD order is not cancellable';
  end if;

  if v_order.stock_reserved then
    for v_item in
      select product_id, sum(quantity)::integer as quantity
      from public.order_items
      where order_id = p_order_id
      group by product_id
    loop
      update public.products
      set stock = stock + v_item.quantity,
          updated_at = now()
      where id = v_item.product_id;
    end loop;
  end if;

  update public.orders
  set status = 'Dibatalkan',
      stock_reserved = false,
      updated_at = now()
  where id = p_order_id;
end;
$$;

create or replace function public.update_pending_order_shipping_address(
  p_order_id uuid,
  p_shipping_address jsonb
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if jsonb_typeof(p_shipping_address) <> 'object'
     or coalesce(trim(p_shipping_address ->> 'name'), '') = ''
     or coalesce(trim(p_shipping_address ->> 'address'), '') = '' then
    raise exception 'A valid shipping address is required';
  end if;

  update public.orders
  set shipping_address = p_shipping_address,
      updated_at = now()
  where id = p_order_id
    and user_id = (select auth.uid())
    and status = 'Belum Bayar';
  if not found then
    raise exception 'Order address cannot be changed';
  end if;
end;
$$;

create or replace function public.process_midtrans_notification(
  p_order_code text,
  p_transaction_status text,
  p_payment_type text,
  p_transaction_id text,
  p_gross_amount integer,
  p_fraud_status text default null
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_order public.orders%rowtype;
  v_item record;
  v_next_status text;
  v_can_reserve boolean := true;
  v_was_paid boolean;
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise exception 'Service role required';
  end if;

  select * into v_order
  from public.orders
  where order_code = p_order_code
    and payment_method <> 'COD (Bayar di Tempat)'
  for update;
  if not found then
    raise exception 'Order not found';
  end if;
  if p_gross_amount <> v_order.total then
    raise exception 'Payment amount does not match order';
  end if;

  v_was_paid := v_order.status in ('Dikemas', 'Dikirim', 'Selesai');
  v_next_status := v_order.status;
  if p_transaction_status in ('settlement', 'capture')
     and (p_transaction_status <> 'capture' or p_fraud_status = 'accept') then
    if not v_was_paid and not v_order.stock_reserved then
      for v_item in
        select product_id, sum(quantity)::integer as quantity
        from public.order_items
        where order_id = v_order.id
        group by product_id
        order by product_id
      loop
        perform 1
        from public.products
        where id = v_item.product_id and stock >= v_item.quantity
        for update;
        if not found then
          v_can_reserve := false;
          exit;
        end if;
      end loop;

      if v_can_reserve then
        for v_item in
          select product_id, sum(quantity)::integer as quantity
          from public.order_items
          where order_id = v_order.id
          group by product_id
          order by product_id
        loop
          update public.products
          set stock = stock - v_item.quantity,
              updated_at = now()
          where id = v_item.product_id;
        end loop;
      end if;
    end if;

    v_next_status := case
      when v_was_paid then v_order.status
      when v_can_reserve then 'Dikemas'
      else 'Perlu Penanganan'
    end;
    update public.orders
    set status = v_next_status,
        stock_reserved = false,
        updated_at = now()
    where id = v_order.id;

    if not v_was_paid and v_can_reserve then
      update public.products p
      set sold_count = p.sold_count + oi.quantity,
          updated_at = now()
      from (
        select product_id, sum(quantity)::integer as quantity
        from public.order_items
        where order_id = v_order.id
        group by product_id
      ) oi
      where p.id = oi.product_id;
    end if;
  elsif p_transaction_status in ('expire', 'cancel', 'deny', 'failure')
        and v_order.status = 'Belum Bayar' then
    if v_order.stock_reserved then
      for v_item in
        select product_id, sum(quantity)::integer as quantity
        from public.order_items
        where order_id = v_order.id
        group by product_id
      loop
        update public.products
        set stock = stock + v_item.quantity,
            updated_at = now()
        where id = v_item.product_id;
      end loop;
    end if;

    v_next_status := case p_transaction_status
      when 'expire' then 'Kedaluwarsa'
      when 'cancel' then 'Dibatalkan'
      when 'deny' then 'Pembayaran Ditolak'
      else 'Pembayaran Gagal'
    end;
    update public.orders
    set status = v_next_status,
        stock_reserved = false,
        updated_at = now()
    where id = v_order.id;
  end if;

  insert into public.midtrans_payments (
    order_id, order_code, transaction_id, payment_type, status,
    gross_amount, last_notified_at
  )
  values (
    v_order.id, v_order.order_code, p_transaction_id, p_payment_type,
    p_transaction_status, p_gross_amount, now()
  )
  on conflict (order_id) do update
  set transaction_id = excluded.transaction_id,
      payment_type = excluded.payment_type,
      status = case
    when midtrans_payments.status in ('settlement', 'capture')
          and excluded.status not in ('settlement', 'capture')
      and excluded.status <> 'refund'
      then midtrans_payments.status
    when midtrans_payments.status in (
      'expire', 'cancel', 'deny', 'failure', 'refund'
    ) and excluded.status = 'pending'
      then midtrans_payments.status
        else excluded.status
      end,
      gross_amount = excluded.gross_amount,
      last_notified_at = excluded.last_notified_at,
      updated_at = now();

  return v_next_status;
end;
$$;

revoke execute on function public.create_pending_order(
  text, text, text, integer, integer, jsonb, jsonb
) from public, anon;
grant execute on function public.create_pending_order(
  text, text, text, integer, integer, jsonb, jsonb
) to authenticated;
grant execute on function public.confirm_cod_order(uuid) to authenticated;
grant execute on function public.cancel_pending_cod_order(uuid) to authenticated;
grant execute on function public.update_pending_order_shipping_address(
  uuid, jsonb
) to authenticated;
revoke execute on function public.confirm_cod_order(uuid) from public, anon;
revoke execute on function public.cancel_pending_cod_order(uuid) from public, anon;
revoke execute on function public.update_pending_order_shipping_address(
  uuid, jsonb
) from public, anon;
revoke execute on function public.process_midtrans_notification(
  text, text, text, text, integer, text
) from public, anon, authenticated;
grant execute on function public.process_midtrans_notification(
  text, text, text, text, integer, text
) to service_role;
