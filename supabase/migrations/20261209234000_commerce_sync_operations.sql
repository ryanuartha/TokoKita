alter table public.orders
  add column carrier text;

grant execute on function public.is_app_admin() to authenticated;
grant execute on function public.can_access_conversation(uuid) to authenticated;

create or replace function public.touch_support_conversation_on_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.support_conversations
  set updated_at = now()
  where id = new.conversation_id;
  return new;
end;
$$;

create trigger support_messages_touch_conversation
  after insert on public.support_messages
  for each row execute function public.touch_support_conversation_on_message();

create policy orders_admin_read
  on public.orders for select to authenticated
  using (public.is_app_admin());

create policy profiles_admin_read
  on public.profiles for select to authenticated
  using (public.is_app_admin());

create policy return_requests_admin_read
  on public.return_requests for select to authenticated
  using (public.is_app_admin());

create or replace function public.replace_user_cart(p_items jsonb)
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
  if p_items is null or jsonb_typeof(p_items) <> 'array' then
    raise exception 'Cart items must be an array';
  end if;
  if jsonb_array_length(p_items) > 50 then
    raise exception 'Cart contains too many variants';
  end if;
  if exists (
    select 1
    from jsonb_to_recordset(p_items) as i(
      product_id text,
      quantity integer,
      selected_size text,
      selected_color text
    )
    left join public.products p on p.id = i.product_id
    where coalesce(i.product_id, '') = ''
       or i.quantity is null
       or i.quantity not between 1 and 99
       or p.id is null
       or not p.is_active
       or (
         cardinality(p.available_sizes) > 0
         and coalesce(i.selected_size, '') <> all(p.available_sizes)
       )
       or (
         cardinality(p.available_colors) > 0
         and coalesce(i.selected_color, '') <> all(p.available_colors)
       )
  ) then
    raise exception 'Cart contains an unavailable item or variant';
  end if;

  delete from public.cart_items where user_id = v_user_id;
  insert into public.cart_items (
    user_id, product_id, quantity, selected_size, selected_color
  )
  select v_user_id, i.product_id, i.quantity,
         coalesce(i.selected_size, ''), coalesce(i.selected_color, '')
  from jsonb_to_recordset(p_items) as i(
    product_id text,
    quantity integer,
    selected_size text,
    selected_color text
  );
end;
$$;

create or replace function public.replace_user_favorites(p_product_ids text[])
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
  if coalesce(cardinality(p_product_ids), 0) > 1000 then
    raise exception 'Too many favorite products';
  end if;
  if exists (
    select 1
    from unnest(coalesce(p_product_ids, array[]::text[])) as requested(product_id)
    left join public.products p on p.id = requested.product_id
    where coalesce(requested.product_id, '') = ''
       or p.id is null
       or not p.is_active
  ) then
    raise exception 'Favorites contain an unavailable product';
  end if;

  delete from public.favorites where user_id = v_user_id;
  insert into public.favorites (user_id, product_id)
  select distinct v_user_id, requested.product_id
  from unnest(coalesce(p_product_ids, array[]::text[])) as requested(product_id);
end;
$$;

create or replace function public.admin_update_order_fulfillment(
  p_order_id uuid,
  p_status text,
  p_carrier text default null,
  p_tracking_number text default null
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
  ) then
    raise exception 'Carrier and tracking number are required';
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
      updated_at = now()
  where id = p_order_id;
end;
$$;

create or replace function public.admin_resolve_return_request(
  p_return_request_id uuid,
  p_approved boolean
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_status text;
begin
  if not public.is_app_admin() then
    raise exception 'Administrator access required';
  end if;
  update public.return_requests
  set status = case
        when p_approved then 'Disetujui (Menunggu Refund)'
        else 'Ditolak'
      end,
      updated_at = now()
  where id = p_return_request_id
    and status = 'Menunggu Tinjauan'
  returning status into v_status;
  if not found then
    raise exception 'Return request is not awaiting review';
  end if;
  return v_status;
end;
$$;

create or replace function public.admin_mark_return_refunded(
  p_return_request_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_app_admin() then
    raise exception 'Administrator access required';
  end if;
  update public.return_requests
  set status = 'Refund Selesai',
      updated_at = now()
  where id = p_return_request_id
    and status = 'Disetujui (Menunggu Refund)';
  if not found then
    raise exception 'Return request is not awaiting a refund';
  end if;
end;
$$;

create or replace function public.aggregate_product_review()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.products
  set rating = case
        when review_count = 0 then new.rating
        else ((rating * review_count) + new.rating) / (review_count + 1)
      end,
      review_count = review_count + 1,
      updated_at = now()
  where id = new.product_id;
  return new;
end;
$$;

create trigger reviews_aggregate_product_rating
  after insert on public.reviews
  for each row execute function public.aggregate_product_review();

revoke execute on function public.replace_user_cart(jsonb) from public, anon;
grant execute on function public.replace_user_cart(jsonb) to authenticated;
revoke execute on function public.replace_user_favorites(text[])
  from public, anon;
grant execute on function public.replace_user_favorites(text[])
  to authenticated;
revoke execute on function public.admin_update_order_fulfillment(
  uuid, text, text, text
) from public, anon;
grant execute on function public.admin_update_order_fulfillment(
  uuid, text, text, text
) to authenticated;
revoke execute on function public.admin_resolve_return_request(uuid, boolean)
  from public, anon;
grant execute on function public.admin_resolve_return_request(uuid, boolean)
  to authenticated;
revoke execute on function public.admin_mark_return_refunded(uuid)
  from public, anon;
grant execute on function public.admin_mark_return_refunded(uuid)
  to authenticated;
