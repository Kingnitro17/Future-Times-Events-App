-- Notification pipeline foundation.
-- Business code inserts into public.notifications; this migration queues each
-- insert exactly once for trusted backend delivery. No client can write jobs.

create table if not exists public.notification_preferences (
  user_id uuid primary key references auth.users(id) on delete cascade,
  push_enabled boolean not null default true,
  marketing_enabled boolean not null default false,
  quiet_hours_start time,
  quiet_hours_end time,
  timezone text not null default 'Africa/Harare',
  updated_at timestamptz not null default now()
);

alter table public.notification_preferences enable row level security;
drop policy if exists "Users manage own notification preferences" on public.notification_preferences;
create policy "Users manage own notification preferences"
  on public.notification_preferences for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

-- Production already has a legacy email-shaped notification_jobs table.
-- Keep it untouched and use a dedicated push-delivery queue.
create table if not exists public.notification_delivery_queue (
  id uuid primary key default gen_random_uuid(),
  notification_id uuid references public.notifications(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  kind text not null,
  payload jsonb not null default '{}'::jsonb,
  status text not null default 'pending'
    check (status in ('pending','processing','sent','failed','cancelled')),
  attempts integer not null default 0 check (attempts >= 0),
  available_at timestamptz not null default now(),
  locked_at timestamptz,
  locked_by text,
  sent_at timestamptz,
  last_error text,
  idempotency_key text not null unique,
  created_at timestamptz not null default now()
);

alter table public.notification_delivery_queue enable row level security;
create index if not exists notification_jobs_dispatch_idx
  on public.notification_delivery_queue(status, available_at);

create table if not exists public.notification_delivery_attempts (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references public.notification_delivery_queue(id) on delete cascade,
  device_token_id uuid references public.user_fcm_tokens(id) on delete set null,
  outcome text not null check (outcome in ('sent','retry','invalid','failed')),
  provider_message_id text,
  error_code text,
  error_message text,
  created_at timestamptz not null default now()
);

alter table public.notification_delivery_attempts enable row level security;

create or replace function public.enqueue_notification_job()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.notification_delivery_queue
    (notification_id, user_id, kind, payload, idempotency_key)
  values
    (new.id, new.user_id, coalesce(new.type, 'general'),
     jsonb_build_object(
       'title', new.title,
       'body', coalesce(new.message, ''),
       'payload', jsonb_build_object('event_id', new.event_id)
     ),
     'notification:' || new.id::text)
  on conflict (idempotency_key) do nothing;
  return new;
end;
$$;

drop trigger if exists notifications_enqueue_job on public.notifications;
create trigger notifications_enqueue_job
after insert on public.notifications
for each row execute function public.enqueue_notification_job();

-- Only the trusted backend may claim or mutate jobs.
revoke all on public.notification_delivery_queue from anon, authenticated;
revoke all on public.notification_delivery_attempts from anon, authenticated;
revoke all on function public.enqueue_notification_job() from public, anon, authenticated;

create or replace function public.claim_notification_jobs(p_worker text, p_limit integer default 50)
returns setof public.notification_delivery_queue
language plpgsql
security definer
set search_path = public
as $$
begin
  return query
  with claimed as (
    select id from public.notification_delivery_queue
    where status in ('pending','failed')
      and available_at <= now()
      and attempts < 5
    order by available_at, created_at
    for update skip locked
    limit least(greatest(p_limit, 1), 100)
  )
  update public.notification_delivery_queue j
  set status = 'processing', locked_at = now(), locked_by = p_worker,
      attempts = j.attempts + 1
  from claimed c where j.id = c.id
  returning j.*;
end;
$$;

create or replace function public.finish_notification_job(
  p_job_id uuid, p_worker text, p_failed boolean
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.notification_delivery_queue
  set status = case when p_failed and attempts < 5 then 'failed' else 'sent' end,
      available_at = case when p_failed and attempts < 5
        then now() + make_interval(secs => least(3600, power(2, attempts)::integer * 30))
        else available_at end,
      sent_at = case when not p_failed then now() else sent_at end,
      locked_at = null, locked_by = null
  where id = p_job_id and status = 'processing' and locked_by = p_worker;
end;
$$;

revoke all on function public.claim_notification_jobs(text, integer) from public, anon, authenticated;
revoke all on function public.finish_notification_job(uuid, text, boolean) from public, anon, authenticated;

