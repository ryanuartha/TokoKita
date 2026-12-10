# TokoKita Back-End

Supabase provides authentication, Postgres, Row Level Security, Realtime,
Storage, and Edge Functions. Database changes are in `supabase/migrations/`;
server functions are in `supabase/functions/`.

## Database setup

Install the Supabase CLI, then run these commands from `Back-End/`:

```shell
supabase login
supabase link --project-ref rqvsmcxykcmwzepaumzu
supabase db push
```

Apply migrations in filename order. Run `supabase/seed.sql` once in the
Supabase SQL Editor to load the catalog; do not rerun it over existing seed
data.

The public reviews grant in
`supabase/migrations/20261210036000_public_reviews_read_access.sql` was applied
manually in the SQL Editor. It grants `anon` access only to the review columns
used by the catalog and remains constrained by RLS. The SQL is idempotent; the
CLI may still list it as pending because the manual execution is not recorded
in the CLI migration history.

## Edge Function secrets

Configure secrets in the Supabase project settings. Do not put these values in
the Flutter app, repository, or committed environment files.

- `MIDTRANS_SERVER_KEY`: Midtrans Sandbox key beginning with `SB-Mid-server-`.
- `BITESHIP_API_KEY`: Biteship Testing key beginning with `biteship_test.`.
- `BITESHIP_ORIGIN_POSTAL_CODE`
- `BITESHIP_ORIGIN_CONTACT_NAME`
- `BITESHIP_ORIGIN_PHONE`
- `BITESHIP_ORIGIN_ADDRESS`
- `BITESHIP_WEBHOOK_SECRET`: strong shared secret for webhook validation.
- `BITESHIP_COURIERS`: optional courier allow-list.

Supabase provides `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and
`SUPABASE_SERVICE_ROLE_KEY` to Edge Functions. Never copy the service-role key
into the Flutter client.

Deploy from `Back-End/`:

```shell
supabase functions deploy create-snap-transaction
supabase functions deploy sync-midtrans-status
supabase functions deploy cancel-snap-transaction
supabase functions deploy midtrans-notification
supabase functions deploy refund-approved-return
supabase functions deploy biteship-rates
supabase functions deploy biteship-create-shipment
supabase functions deploy biteship-webhook
```

## Webhooks

Set the Midtrans Sandbox Payment Notification URL to:

```text
https://rqvsmcxykcmwzepaumzu.supabase.co/functions/v1/midtrans-notification
```

Configure the Biteship Testing webhook for `order.status`, `order.price`, and
`order.waybill_id` at:

```text
https://rqvsmcxykcmwzepaumzu.supabase.co/functions/v1/biteship-webhook
```

Use the `x-tokokita-biteship-secret` header with the same value as
`BITESHIP_WEBHOOK_SECRET`. Testing mode must remain enabled for both providers;
do not use live credentials while testing.

## Admin access and email links

Grant admin access only to the designated authenticated user by adding that
user's UUID to `public.admin_users` in the SQL Editor. RLS and the
`is_app_admin()` checks enforce admin permissions.

For Android email confirmation, add
`id.tokokita.app://auth-callback` to Supabase Authentication → URL
Configuration → Redirect URLs.
