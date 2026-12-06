-- Dry-run and approval-gated cleanup for expired public events.
-- Review the result and explicitly replace the approved IDs before execution.

-- Dry run: identify expired published/scheduled/approved events and dependencies.
select
  e.id,
  e.title,
  e.status,
  e.starts_at,
  e.ends_at,
  coalesce((select count(*) from public.tickets t where t.event_id = e.id), 0) as tickets,
  coalesce((select count(*) from public.ticket_orders o where o.event_id = e.id), 0) as ticket_orders,
  coalesce((select count(*) from public.ft_service_bookings b where b.event_id = e.id), 0) as service_bookings
from public.events e
where e.status in ('published', 'scheduled', 'approved')
  and coalesce(
    e.ends_at,
    e.starts_at,
    (e.date + coalesce(e.end_time, e.time, '23:59:59'::time))::timestamptz
  ) < now()
order by coalesce(e.ends_at, e.starts_at);

-- Approval gate: populate only after the owner approves specific IDs.
-- create temporary table approved_expired_events (id uuid primary key);
-- insert into approved_expired_events values ('REVIEWED-ID-HERE');

-- Archive only records with no tickets, orders, service bookings or payment
-- dependencies. Never delete financial or customer-history records.
-- begin;
-- update public.events e
-- set status = 'archived', updated_at = now()
-- where e.id in (select id from approved_expired_events)
--   and not exists (select 1 from public.tickets t where t.event_id = e.id)
--   and not exists (select 1 from public.ticket_orders o where o.event_id = e.id)
--   and not exists (select 1 from public.ft_service_bookings b where b.event_id = e.id);
-- commit;
