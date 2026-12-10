alter table public.orders
  add column completed_at timestamptz;

create or replace function public.set_order_completed_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.status = 'Selesai' and old.status <> 'Selesai' then
    new.completed_at = now();
  elsif new.status <> 'Selesai' then
    new.completed_at = null;
  end if;
  return new;
end;
$$;

create trigger orders_set_completed_at
  before update on public.orders
  for each row execute function public.set_order_completed_at();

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
    select 1
    from public.orders
    where id = p_order_id
      and user_id = (select auth.uid())
      and status = 'Selesai'
      and completed_at >= now() - interval '7 days'
      and completed_at <= now()
  ) then
    raise exception 'Order is not eligible for return';
  end if;

  insert into public.return_requests (order_id, user_id, reason)
  values (p_order_id, (select auth.uid()), trim(p_reason))
  returning id into v_request_id;
  return v_request_id;
end;
$$;

revoke execute on function public.request_order_return(uuid, text)
  from public, anon;
grant execute on function public.request_order_return(uuid, text)
  to authenticated;

create or replace function public.set_primary_address(p_address_id uuid)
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
  if p_address_id is not null and not exists (
    select 1
    from public.addresses
    where id = p_address_id and user_id = v_user_id
  ) then
    raise exception 'Address does not belong to the current user';
  end if;

  update public.addresses
  set is_primary = false,
      updated_at = now()
  where user_id = v_user_id and is_primary;

  if p_address_id is not null then
    update public.addresses
    set is_primary = true,
        updated_at = now()
    where id = p_address_id and user_id = v_user_id;
  end if;
end;
$$;

revoke execute on function public.set_primary_address(uuid) from public, anon;
grant execute on function public.set_primary_address(uuid) to authenticated;
