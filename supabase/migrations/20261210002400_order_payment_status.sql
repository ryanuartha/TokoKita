alter table public.orders
  add column payment_status text not null default 'pending'
  check (payment_status in ('pending', 'paid', 'failed', 'refunded'));

update public.orders o
set payment_status = case
  when p.status = 'settlement' then 'paid'
  when p.status = 'capture'
       and o.status in ('Dikemas', 'Dikirim', 'Selesai') then 'paid'
  when p.status = 'capture' then 'pending'
  when p.status in ('refund', 'partial_refund') then 'refunded'
  when p.status in ('expire', 'cancel', 'deny', 'failure') then 'failed'
  when p.status = 'pending' then 'pending'
  when o.payment_method <> 'COD (Bayar di Tempat)'
       and o.status in ('Dikemas', 'Dikirim', 'Selesai') then 'paid'
  when o.status in (
    'Kedaluwarsa', 'Dibatalkan', 'Pembayaran Ditolak', 'Pembayaran Gagal'
  ) then 'failed'
  else 'pending'
end
from public.midtrans_payments p
where p.order_id = o.id;

update public.orders
set payment_status = case
  when payment_method <> 'COD (Bayar di Tempat)'
       and status in ('Dikemas', 'Dikirim', 'Selesai') then 'paid'
  when status in (
    'Kedaluwarsa', 'Dibatalkan', 'Pembayaran Ditolak', 'Pembayaran Gagal'
  ) then 'failed'
  else 'pending'
end
where not exists (
  select 1
  from public.midtrans_payments p
  where p.order_id = orders.id
);

create or replace function public.sync_order_payment_status()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_payment_status text;
begin
  if new.status = 'capture' then
    select case
      when status in ('Dikemas', 'Dikirim', 'Selesai') then 'paid'
      else 'pending'
    end
    into v_payment_status
    from public.orders
    where id = new.order_id;
  else
    v_payment_status := case new.status
      when 'settlement' then 'paid'
      when 'refund' then 'refunded'
      when 'partial_refund' then 'refunded'
      when 'expire' then 'failed'
      when 'cancel' then 'failed'
      when 'deny' then 'failed'
      when 'failure' then 'failed'
      when 'pending' then 'pending'
      else null
    end;
  end if;
  if v_payment_status is not null then
    update public.orders
    set payment_status = v_payment_status
    where id = new.order_id;
  end if;
  return new;
end;
$$;

create trigger midtrans_payments_sync_order_payment_status
  after insert or update of status on public.midtrans_payments
  for each row execute function public.sync_order_payment_status();
