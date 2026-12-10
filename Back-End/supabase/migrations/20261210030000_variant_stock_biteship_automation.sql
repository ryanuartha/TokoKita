create table public.product_variants (
  id uuid primary key default gen_random_uuid(),
  product_id text not null references public.products(id) on delete cascade,
  sku text not null unique,
  selected_size text not null default '',
  selected_color text not null default '',
  stock integer not null default 0 check (stock >= 0),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (product_id, selected_size, selected_color)
);

insert into public.product_variants (
  product_id, sku, selected_size, selected_color, stock
)
select distinct
  p.id,
  p.id || '-' || md5(coalesce(size.value, '') || chr(31) || coalesce(color.value, '')),
  coalesce(size.value, ''),
  coalesce(color.value, ''),
  case
    when coalesce(size.value, '') = case
           when 'M' = any(p.available_sizes) then 'M'
           else coalesce(p.available_sizes[1], '')
         end
     and coalesce(color.value, '') = case
           when 'Hitam' = any(p.available_colors) then 'Hitam'
           else coalesce(p.available_colors[1], '')
         end
      then p.stock
    else 0
  end
from public.products p
cross join lateral unnest(
  case when cardinality(p.available_sizes) = 0
       then array['']::text[] else p.available_sizes end
) as size(value)
cross join lateral unnest(
  case when cardinality(p.available_colors) = 0
       then array['']::text[] else p.available_colors end
) as color(value);

insert into public.product_variants (
  product_id, sku, selected_size, selected_color, stock, is_active
)
select distinct
  oi.product_id,
  oi.product_id || '-' || md5(
    coalesce(oi.selected_size, '') || chr(31) || coalesce(oi.selected_color, '')
  ),
  coalesce(oi.selected_size, ''),
  coalesce(oi.selected_color, ''),
  0,
  false
from public.order_items oi
on conflict (product_id, selected_size, selected_color) do nothing;

alter table public.order_items
  add column variant_id uuid references public.product_variants(id) on delete restrict,
  add column variant_sku text;

update public.order_items oi
set variant_id = pv.id,
    variant_sku = pv.sku
from public.product_variants pv
where pv.product_id = oi.product_id
  and pv.selected_size = coalesce(oi.selected_size, '')
  and pv.selected_color = coalesce(oi.selected_color, '');

alter table public.order_items
  alter column variant_id set not null;

alter table public.products alter column stock set default 0;
alter table public.profiles
  add column theme_mode text not null default 'light'
    check (theme_mode in ('light', 'dark'));
grant update (theme_mode) on public.profiles to authenticated;
alter table public.product_variants enable row level security;

grant select on public.product_variants to anon, authenticated;
grant insert, update, delete on public.product_variants to authenticated;

create policy active_product_variants_are_public
  on public.product_variants for select to anon, authenticated
  using (is_active);
create policy admins_manage_product_variants
  on public.product_variants for all to authenticated
  using (public.is_app_admin())
  with check (public.is_app_admin());

create trigger product_variants_set_updated_at
before update on public.product_variants
for each row execute function public.set_updated_at();

create or replace function public.keep_product_stock_as_variant_total()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if current_setting('tokokita.sync_product_variant_stock', true) = 'on' then
    return new;
  end if;
  select coalesce(sum(pv.stock), 0)::integer
    into new.stock
  from public.product_variants pv
  where pv.product_id = new.id and pv.is_active;
  return new;
end;
$$;

create trigger products_stock_is_variant_total
before update of stock on public.products
for each row execute function public.keep_product_stock_as_variant_total();

create or replace function public.refresh_product_stock_from_variants()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_product_id text;
begin
  if tg_op = 'DELETE' then
    v_product_id := old.product_id;
  else
    v_product_id := new.product_id;
  end if;
  perform set_config('tokokita.sync_product_variant_stock', 'on', true);
  update public.products p
  set stock = coalesce((
    select sum(pv.stock)::integer
    from public.product_variants pv
    where pv.product_id = v_product_id and pv.is_active
  ), 0),
      updated_at = now()
  where p.id = v_product_id;
  perform set_config('tokokita.sync_product_variant_stock', 'off', true);

  if tg_op = 'UPDATE' and old.product_id is distinct from new.product_id then
    perform set_config('tokokita.sync_product_variant_stock', 'on', true);
    update public.products p
    set stock = coalesce((
      select sum(pv.stock)::integer
      from public.product_variants pv
      where pv.product_id = old.product_id and pv.is_active
    ), 0),
        updated_at = now()
    where p.id = old.product_id;
    perform set_config('tokokita.sync_product_variant_stock', 'off', true);
  end if;
  return null;
end;
$$;

create trigger product_variants_refresh_product_stock_insert
after insert
on public.product_variants
for each row execute function public.refresh_product_stock_from_variants();

create trigger product_variants_refresh_product_stock_update
after update of stock, product_id, is_active
on public.product_variants
for each row execute function public.refresh_product_stock_from_variants();

create trigger product_variants_refresh_product_stock_delete
after delete
on public.product_variants
for each row execute function public.refresh_product_stock_from_variants();

create or replace function public.sync_product_variant_options()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_sizes text[] := case when cardinality(new.available_sizes) = 0
    then array['']::text[] else new.available_sizes end;
  v_colors text[] := case when cardinality(new.available_colors) = 0
    then array['']::text[] else new.available_colors end;
  v_default_size text := case
    when 'M' = any(new.available_sizes) then 'M'
    else coalesce(new.available_sizes[1], '')
  end;
  v_default_color text := case
    when 'Hitam' = any(new.available_colors) then 'Hitam'
    else coalesce(new.available_colors[1], '')
  end;
  v_initial_stock integer := case when tg_op = 'INSERT' then new.stock else 0 end;
begin
  if exists (
    select 1
    from public.product_variants pv
    where pv.product_id = new.id
      and pv.is_active
      and (
        (
          pv.stock > 0
          or exists (
            select 1
            from public.order_items oi
            join public.orders o on o.id = oi.order_id
            where oi.variant_id = pv.id
              and o.status = 'Belum Bayar'
          )
        )
        and (
          not (coalesce(pv.selected_size, '') = any(v_sizes)
          and coalesce(pv.selected_color, '') = any(v_colors))
        )
      )
  ) then
    raise exception 'Set removed variant stock to zero before removing its option';
  end if;

  update public.product_variants pv
  set is_active = (
    coalesce(pv.selected_size, '') = any(v_sizes)
    and coalesce(pv.selected_color, '') = any(v_colors)
  )
  where pv.product_id = new.id;

  insert into public.product_variants (
    product_id, sku, selected_size, selected_color, stock
  )
  select
    new.id,
    new.id || '-' || md5(size.value || chr(31) || color.value),
    size.value,
    color.value,
    case
      when size.value = v_default_size and color.value = v_default_color
        then v_initial_stock
      else 0
    end
  from unnest(v_sizes) as size(value)
  cross join unnest(v_colors) as color(value)
  on conflict (product_id, selected_size, selected_color)
  do update set is_active = true;
  return new;
end;
$$;

create or replace function public.admin_update_product_variant_stocks(
  p_product_id text,
  p_variants jsonb
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_variant record;
  v_variant_count integer;
begin
  if not public.is_app_admin() then
    raise exception 'Administrator access required';
  end if;
  if p_product_id is null or p_variants is null
     or jsonb_typeof(p_variants) is distinct from 'array' then
    raise exception 'Invalid product variant stock update';
  end if;

  if not exists (
    select 1 from public.products where id = p_product_id
  ) then
    raise exception 'Product was not found';
  end if;

  select count(*) into v_variant_count
  from public.product_variants
  where product_id = p_product_id and is_active;
  if jsonb_array_length(p_variants) <> v_variant_count then
    raise exception 'Variant list changed; reload before saving stock';
  end if;
  if exists (
    select 1
    from jsonb_to_recordset(p_variants) as v(sku text, stock integer)
    left join public.product_variants pv
      on pv.product_id = p_product_id
     and pv.sku = v.sku
     and pv.is_active
    where v.sku is null or v.stock is null or v.stock < 0
       or pv.id is null
  ) then
    raise exception 'Invalid variant SKU or stock value';
  end if;
  if (
    select count(*) from jsonb_to_recordset(p_variants) as v(sku text, stock integer)
  ) <> (
    select count(distinct v.sku)
    from jsonb_to_recordset(p_variants) as v(sku text, stock integer)
  ) then
    raise exception 'Duplicate variant SKU';
  end if;

  for v_variant in
    select v.sku, v.stock
    from jsonb_to_recordset(p_variants) as v(sku text, stock integer)
    order by v.sku
  loop
    update public.product_variants
    set stock = v_variant.stock
    where product_id = p_product_id
      and sku = v_variant.sku
      and is_active;
  end loop;
end;
$$;

revoke execute on function public.admin_update_product_variant_stocks(text, jsonb)
  from public, anon;
grant execute on function public.admin_update_product_variant_stocks(text, jsonb)
  to authenticated;

create trigger products_sync_variant_options
after insert or update of available_sizes, available_colors
on public.products
for each row execute function public.sync_product_variant_options();

alter table public.shipping_quotes
  add column collection_method text not null default 'pickup'
    check (collection_method in ('pickup', 'drop_off'));

alter table public.orders
  add column shipping_status text;

create table public.shipping_shipments (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null unique references public.orders(id) on delete cascade,
  reference_id text not null unique,
  biteship_order_id text unique,
  tracking_id text unique,
  waybill_id text,
  courier_company text,
  courier_type text,
  tracking_url text,
  provider_status text,
  state text not null default 'booking'
    check (state in ('booking', 'awaiting_waybill', 'booked', 'failed', 'manual_review')),
  error_message text,
  last_event jsonb not null default '{}'::jsonb,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.shipping_status_events (
  id uuid primary key default gen_random_uuid(),
  delivery_id text unique,
  order_id uuid not null references public.orders(id) on delete cascade,
  event text not null,
  provider_status text,
  description text not null default '',
  payload jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

alter table public.shipping_shipments enable row level security;
alter table public.shipping_status_events enable row level security;

grant select on public.shipping_shipments, public.shipping_status_events
  to authenticated;

create policy users_read_own_shipping_shipments
  on public.shipping_shipments for select to authenticated
  using (
    exists (
      select 1 from public.orders o
      where o.id = shipping_shipments.order_id
        and (o.user_id = (select auth.uid()) or public.is_app_admin())
    )
  );
create policy users_read_own_shipping_status_events
  on public.shipping_status_events for select to authenticated
  using (
    exists (
      select 1 from public.orders o
      where o.id = shipping_status_events.order_id
        and (o.user_id = (select auth.uid()) or public.is_app_admin())
    )
  );

create trigger shipping_shipments_set_updated_at
before update on public.shipping_shipments
for each row execute function public.set_updated_at();

create or replace function public.admin_claim_biteship_shipment(p_order_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_order public.orders%rowtype;
  v_shipment public.shipping_shipments%rowtype;
  v_inserted integer;
begin
  if not public.is_app_admin() then
    raise exception 'Administrator access required';
  end if;
  select * into v_order
  from public.orders
  where id = p_order_id
  for update;
  if not found or v_order.status <> 'Dikemas' then
    raise exception 'Only packed orders can be shipped';
  end if;
  if v_order.payment_method <> 'COD (Bayar di Tempat)'
     and v_order.payment_status <> 'paid' then
    raise exception 'Order payment is not confirmed';
  end if;
  if v_order.shipping_quote_id is null then
    raise exception 'Order has no Biteship shipping quote';
  end if;

  insert into public.shipping_shipments (order_id, reference_id, created_by)
  values (v_order.id, v_order.order_code, auth.uid())
  on conflict (order_id) do nothing;
  get diagnostics v_inserted = row_count;

  select * into v_shipment
  from public.shipping_shipments
  where order_id = v_order.id
  for update;
  if v_shipment.state in ('booked', 'awaiting_waybill') then
    return jsonb_build_object(
      'claimed', false,
      'state', v_shipment.state,
      'waybill_id', v_shipment.waybill_id
    );
  end if;
  if v_shipment.state = 'manual_review'
     or (v_shipment.state = 'booking' and v_inserted = 0) then
    raise exception 'Shipment is already being booked or needs manual review';
  end if;

  update public.shipping_shipments
  set state = 'booking',
      error_message = null,
      created_by = auth.uid()
  where id = v_shipment.id;
  return jsonb_build_object(
    'claimed', true,
    'reference_id', v_shipment.reference_id
  );
end;
$$;

revoke execute on function public.admin_claim_biteship_shipment(uuid)
  from public, anon;
grant execute on function public.admin_claim_biteship_shipment(uuid)
  to authenticated;

alter function public.create_pending_order(
  text, text, text, integer, integer, jsonb, jsonb, uuid
) rename to create_pending_order_aggregate;
revoke execute on function public.create_pending_order_aggregate(
  text, text, text, integer, integer, jsonb, jsonb, uuid
) from public, anon, authenticated;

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
  v_order_id uuid;
  v_item record;
  v_variant_id uuid;
  v_variant_stock integer;
  v_sku text;
begin
  if auth.uid() is null then
    raise exception 'Authentication required';
  end if;
  for v_item in
    select i.product_id,
           coalesce(i.selected_size, '') as selected_size,
           coalesce(i.selected_color, '') as selected_color,
           sum(i.quantity)::integer as quantity
    from jsonb_to_recordset(p_items) as i(
      product_id text,
      quantity integer,
      selected_size text,
      selected_color text
    )
    group by i.product_id, coalesce(i.selected_size, ''),
      coalesce(i.selected_color, '')
    order by i.product_id, coalesce(i.selected_size, ''),
      coalesce(i.selected_color, '')
  loop
    select pv.id, pv.sku, pv.stock
      into v_variant_id, v_sku, v_variant_stock
    from public.product_variants pv
    where pv.product_id = v_item.product_id
      and pv.selected_size = v_item.selected_size
      and pv.selected_color = v_item.selected_color
      and pv.is_active
    for update;
    if not found then
      raise exception 'Product variant is unavailable for %', v_item.product_id;
    end if;
    if v_variant_stock < v_item.quantity then
      raise exception 'Insufficient stock for SKU %', v_sku;
    end if;
  end loop;

  v_order_id := public.create_pending_order_aggregate(
    p_order_code,
    p_payment_method,
    p_voucher_code,
    p_shipping_fee,
    p_discount_amount,
    p_shipping_address,
    p_items,
    p_shipping_quote_id
  );

  for v_item in
    select oi.id, oi.product_id, oi.selected_size, oi.selected_color,
           oi.quantity, pv.id as variant_id, pv.sku
    from public.order_items oi
    join public.product_variants pv
      on pv.product_id = oi.product_id
     and pv.selected_size = coalesce(oi.selected_size, '')
     and pv.selected_color = coalesce(oi.selected_color, '')
     and pv.is_active
    where oi.order_id = v_order_id
    order by pv.id
  loop
    update public.order_items
    set variant_id = v_item.variant_id,
        variant_sku = v_item.sku
    where id = v_item.id;
    if p_payment_method <> 'COD (Bayar di Tempat)' then
      update public.product_variants
      set stock = stock - v_item.quantity
      where id = v_item.variant_id
        and stock >= v_item.quantity;
      if not found then
        raise exception 'Insufficient stock for SKU %', v_item.sku;
      end if;
    end if;
  end loop;
  return v_order_id;
end;
$$;

revoke execute on function public.create_pending_order(
  text, text, text, integer, integer, jsonb, jsonb, uuid
) from public, anon;
grant execute on function public.create_pending_order(
  text, text, text, integer, integer, jsonb, jsonb, uuid
) to authenticated;

alter function public.confirm_cod_order(uuid)
  rename to confirm_cod_order_aggregate;
revoke execute on function public.confirm_cod_order_aggregate(uuid)
  from public, anon, authenticated;

create or replace function public.confirm_cod_order(p_order_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_item record;
begin
  if auth.uid() is null then
    raise exception 'Authentication required';
  end if;
  for v_item in
    select oi.variant_id, sum(oi.quantity)::integer as quantity,
           max(oi.variant_sku) as sku
    from public.order_items oi
    where oi.order_id = p_order_id
    group by oi.variant_id
    order by oi.variant_id
  loop
    perform 1
    from public.product_variants pv
    where pv.id = v_item.variant_id
      and pv.stock >= v_item.quantity
    for update;
    if not found then
      raise exception 'Insufficient stock for SKU %', v_item.sku;
    end if;
  end loop;

  perform public.confirm_cod_order_aggregate(p_order_id);

  for v_item in
    select oi.variant_id, sum(oi.quantity)::integer as quantity,
           max(oi.variant_sku) as sku
    from public.order_items oi
    where oi.order_id = p_order_id
    group by oi.variant_id
    order by oi.variant_id
  loop
    update public.product_variants
    set stock = stock - v_item.quantity
    where id = v_item.variant_id
      and stock >= v_item.quantity;
    if not found then
      raise exception 'Insufficient stock for SKU %', v_item.sku;
    end if;
  end loop;
end;
$$;

revoke execute on function public.confirm_cod_order(uuid) from public, anon;
grant execute on function public.confirm_cod_order(uuid) to authenticated;

create or replace function public.restore_reserved_variant_stock()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_item record;
begin
  if old.stock_reserved
     and not new.stock_reserved
     and new.status in (
       'Kedaluwarsa', 'Dibatalkan', 'Pembayaran Ditolak', 'Pembayaran Gagal'
     ) then
    for v_item in
      select oi.variant_id, sum(oi.quantity)::integer as quantity
      from public.order_items oi
      where oi.order_id = new.id
      group by oi.variant_id
      order by oi.variant_id
    loop
      update public.product_variants
      set stock = stock + v_item.quantity
      where id = v_item.variant_id;
      if not found then
        raise exception 'Reserved product variant is missing';
      end if;
    end loop;
  end if;
  return new;
end;
$$;

create trigger orders_restore_reserved_variant_stock
after update of stock_reserved, status on public.orders
for each row execute function public.restore_reserved_variant_stock();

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
        select oi.variant_id, sum(oi.quantity)::integer as quantity
        from public.order_items oi
        where oi.order_id = v_order.id
        group by oi.variant_id
        order by oi.variant_id
      loop
        perform 1
        from public.product_variants pv
        where pv.id = v_item.variant_id
          and pv.is_active
          and pv.stock >= v_item.quantity
        for update;
        if not found then
          v_can_reserve := false;
          exit;
        end if;
      end loop;
      if v_can_reserve then
        for v_item in
          select oi.variant_id, sum(oi.quantity)::integer as quantity
          from public.order_items oi
          where oi.order_id = v_order.id
          group by oi.variant_id
          order by oi.variant_id
        loop
          update public.product_variants
          set stock = stock - v_item.quantity
          where id = v_item.variant_id;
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

alter table public.shipping_shipments
  add column provider_price integer check (provider_price is null or provider_price >= 0);

create or replace function public.apply_biteship_webhook_event(
  p_delivery_id text,
  p_payload jsonb
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_event text := p_payload ->> 'event';
  v_order_id text := nullif(p_payload ->> 'order_id', '');
  v_tracking_id text := nullif(p_payload ->> 'courier_tracking_id', '');
  v_waybill_id text := nullif(p_payload ->> 'courier_waybill_id', '');
  v_status text := nullif(lower(trim(p_payload ->> 'status')), '');
  v_shipment public.shipping_shipments%rowtype;
  v_order public.orders%rowtype;
  v_description text;
  v_price integer;
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise exception 'Service role required';
  end if;
  if p_delivery_id is null or length(p_delivery_id) > 200
     or v_event not in ('order.status', 'order.price', 'order.waybill_id') then
    raise exception 'Invalid Biteship webhook event';
  end if;

  insert into public.shipping_status_events (
    delivery_id, order_id, event, provider_status, description, payload
  )
  select p_delivery_id, s.order_id, v_event, v_status, '', p_payload
  from public.shipping_shipments s
  where (v_order_id is not null and s.biteship_order_id = v_order_id)
     or (v_tracking_id is not null and s.tracking_id = v_tracking_id)
  order by case when s.biteship_order_id = v_order_id then 0 else 1 end
  limit 1
  on conflict (delivery_id) do nothing;
  if not found then
    if exists (
      select 1 from public.shipping_status_events
      where delivery_id = p_delivery_id
    ) then
      return false;
    end if;
    raise exception 'Biteship shipment was not found';
  end if;

  select * into v_shipment
  from public.shipping_shipments
  where (v_order_id is not null and biteship_order_id = v_order_id)
     or (v_tracking_id is not null and tracking_id = v_tracking_id)
  order by case when biteship_order_id = v_order_id then 0 else 1 end
  limit 1
  for update;
  if not found then
    raise exception 'Biteship shipment was not found';
  end if;

  select * into v_order
  from public.orders
  where id = v_shipment.order_id
  for update;
  if not found then
    raise exception 'TokoKita order was not found';
  end if;

  v_description := case v_status
    when 'confirmed' then 'Pengiriman dikonfirmasi kurir'
    when 'allocated' then 'Kurir sedang ditugaskan'
    when 'picking_up' then 'Kurir sedang mengambil paket'
    when 'picked' then 'Paket telah diambil kurir'
    when 'dropping_off' then 'Paket sedang diantar'
    when 'delivered' then 'Paket telah diterima'
    when 'rejected' then 'Pengiriman ditolak kurir'
    when 'cancelled' then 'Pengiriman dibatalkan'
    when 'returned' then 'Paket dikembalikan'
    else coalesce(v_status, 'Informasi pengiriman diperbarui')
  end;
  if v_event = 'order.price' then
    v_price := nullif(p_payload ->> 'price', '')::integer;
  end if;

  update public.shipping_shipments
  set biteship_order_id = coalesce(biteship_order_id, v_order_id),
      tracking_id = coalesce(v_tracking_id, tracking_id),
      waybill_id = coalesce(v_waybill_id, waybill_id),
      tracking_url = coalesce(
        nullif(p_payload ->> 'courier_link', ''),
        tracking_url
      ),
      provider_status = coalesce(v_status, provider_status),
      provider_price = coalesce(v_price, provider_price),
      state = case
        when coalesce(v_waybill_id, waybill_id) is not null then 'booked'
        else state
      end,
      last_event = p_payload
  where id = v_shipment.id;

  update public.shipping_status_events
  set description = v_description
  where delivery_id = p_delivery_id;

  update public.orders
  set shipping_status = coalesce(v_status, shipping_status),
      tracking_number = coalesce(v_waybill_id, tracking_number),
      tracking_url = coalesce(
        nullif(p_payload ->> 'courier_link', ''),
        tracking_url
      ),
      carrier = coalesce(
        nullif(p_payload ->> 'courier_company', ''),
        carrier
      ),
      status = case
        when v_status = 'delivered' and status = 'Dikirim' then 'Selesai'
        when v_event = 'order.waybill_id' and status = 'Dikemas' then 'Dikirim'
        else status
      end,
      updated_at = now()
  where id = v_order.id;

  if v_event = 'order.price' and v_price is not null then
    insert into public.notifications (user_id, type, title, body, data)
    select a.user_id, 'order', 'Biaya pengiriman diperbarui',
      'Biteship mengirim biaya aktual Rp' || v_price ||
      ' untuk pesanan #' || v_order.order_code || '.',
      jsonb_build_object(
        'order_id', v_order.id,
        'order_code', v_order.order_code,
        'provider_price', v_price
      )
    from public.admin_users a;
  elsif v_status is not null
        and v_status is distinct from v_shipment.provider_status then
    insert into public.notifications (user_id, type, title, body, data)
    values (
      v_order.user_id,
      'order',
      'Pembaruan pengiriman',
      v_description || ' untuk pesanan #' || v_order.order_code || '.',
      jsonb_build_object(
        'order_id', v_order.id,
        'order_code', v_order.order_code,
        'shipping_status', v_status
      )
    );
  end if;
  return true;
end;
$$;

revoke execute on function public.apply_biteship_webhook_event(text, jsonb)
  from public, anon, authenticated;
grant execute on function public.apply_biteship_webhook_event(text, jsonb)
  to service_role;

revoke execute on function public.process_midtrans_notification(
  text, text, text, text, integer, text
) from public, anon, authenticated;
grant execute on function public.process_midtrans_notification(
  text, text, text, text, integer, text
) to service_role;
