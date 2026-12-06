-- Move public events to the existing supported `completed` status once their
-- effective end time has passed. No status values are added or changed.

create or replace function public.complete_expired_events()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  changed integer;
begin
  update public.events
  set status = 'completed', updated_at = now()
  where status in ('published', 'sold_out')
    and coalesce(
      ends_at,
      starts_at + interval '4 hours',
      make_timestamptz(
        extract(year from date)::integer,
        extract(month from date)::integer,
        extract(day from date)::integer,
        extract(hour from coalesce(time, '00:00:00'::time)),
        extract(minute from coalesce(time, '00:00:00'::time)),
        extract(second from coalesce(time, '00:00:00'::time)),
        coalesce(timezone, 'Africa/Harare')
      ) + interval '4 hours'
    ) < now();
  get diagnostics changed = row_count;
  return changed;
end;
$$;

revoke all on function public.complete_expired_events() from public, anon, authenticated;

do $$
begin
  if exists (select 1 from cron.job where jobname = 'future_times_complete_expired_events') then
    perform cron.unschedule('future_times_complete_expired_events');
  end if;
  perform cron.schedule(
    'future_times_complete_expired_events',
    '*/15 * * * *',
    $job$select public.complete_expired_events();$job$
  );
end;
$$;
