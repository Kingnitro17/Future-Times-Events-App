# Notification pipeline deployment

The repository now contains the queue migration and an FCM HTTP v1 dispatcher.
They are intentionally prepared but not applied or deployed to the connected
production project.

## Required backend secret

Create a Firebase service-account credential for project
`future-times-events-465e0`, then store the complete JSON document as the
Supabase Edge Function secret `FIREBASE_SERVICE_ACCOUNT_JSON`. Do not commit
the JSON file, put it in Flutter, or print it in logs. The service account only
needs Firebase Cloud Messaging send permission.

The function also requires the platform-provided `SUPABASE_URL` and
`SUPABASE_SERVICE_ROLE_KEY` secrets. The latter must remain server-side.

## Activation sequence

1. Review and apply `20261203090000_notification_pipeline.sql` using the
   project's normal migration approval process.
2. Deploy `supabase/functions/trigger_notification/index.ts` as the existing
   `trigger_notification` function, preserving JWT verification for normal
   calls and allowing only the trusted scheduler/backend to invoke it.
3. Configure a Supabase Cron job or external scheduler to POST to the function
   at a short interval. The job claim operation is idempotent and uses
   `FOR UPDATE SKIP LOCKED`.
4. Add business-event inserts into `public.notifications` from the existing
   trusted payment, ticket, event-lifecycle, and service-booking workflows.
   The database trigger queues each notification once.
5. Add event reminder producers for 24-hour, 3-hour, and 1-hour reminders.
   Use UTC storage and `events.timezone` (default `Africa/Harare`) for the
   business-time calculation; use an idempotency key containing event, user,
   and reminder window.

No live notification is sent by this repository change until the migration,
secret, function deployment, and scheduler are explicitly approved and
configured.
