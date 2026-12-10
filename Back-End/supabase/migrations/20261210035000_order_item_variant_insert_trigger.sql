create or replace function public.assign_order_item_variant()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_sku text;
begin
  select pv.sku
    into v_sku
  from public.product_variants pv
  where pv.id = new.variant_id
    and pv.product_id = new.product_id
    and pv.selected_size = coalesce(new.selected_size, '')
    and pv.selected_color = coalesce(new.selected_color, '')
    and pv.is_active;

  if new.variant_id is null then
    select pv.id, pv.sku
      into new.variant_id, v_sku
    from public.product_variants pv
    where pv.product_id = new.product_id
      and pv.selected_size = coalesce(new.selected_size, '')
      and pv.selected_color = coalesce(new.selected_color, '')
      and pv.is_active;
  end if;

  if new.variant_id is null or v_sku is null then
    raise exception 'An active SKU is required for product %', new.product_id;
  end if;

  new.variant_sku := v_sku;
  return new;
end;
$$;

revoke all on function public.assign_order_item_variant()
  from public, anon, authenticated;

create trigger order_items_assign_variant_before_insert
before insert on public.order_items
for each row execute function public.assign_order_item_variant();
