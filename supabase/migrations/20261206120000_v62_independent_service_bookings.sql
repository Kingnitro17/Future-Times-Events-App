-- V6.2 proposal: independent service hiring.
-- REVIEW/VERIFY IN STAGING BEFORE PRODUCTION. This migration is intentionally
-- not applied by Codex.

alter table public.ft_service_bookings
  add column if not exists customer_id uuid references public.profiles(id)
    on delete cascade;

alter table public.ft_service_bookings
  add column if not exists booking_reference text,
  add column if not exists idempotency_key text;

update public.ft_service_bookings
set customer_id = organizer_id
where customer_id is null and organizer_id is not null;

update public.ft_service_bookings
set booking_reference = 'FT-HIRE-' || upper(substr(replace(id::text, '-', ''), 1, 10))
where booking_reference is null;

create unique index if not exists ft_service_bookings_customer_idempotency_uidx
  on public.ft_service_bookings(customer_id, idempotency_key)
  where idempotency_key is not null;

create unique index if not exists ft_service_bookings_reference_uidx
  on public.ft_service_bookings(booking_reference)
  where booking_reference is not null;

alter table public.notifications
  add column if not exists kind text,
  add column if not exists entity_type text,
  add column if not exists entity_id uuid,
  add column if not exists payload jsonb not null default '{}'::jsonb,
  add column if not exists dedupe_key text;

create unique index if not exists notifications_dedupe_uidx
  on public.notifications(user_id, dedupe_key)
  where dedupe_key is not null;

create or replace function public.notify_independent_hire_request()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.notifications(
    user_id, kind, type, title, message, entity_type, entity_id, payload,
    dedupe_key
  )
  select p.id, 'hire_requested', 'hire_requested', 'New hire request',
    'A customer submitted an independent service hire request.',
    'ft_service_booking', new.id,
    jsonb_build_object('booking_id', new.id, 'booking_reference', new.booking_reference),
    'hire_requested:' || new.id
  from public.profiles p
  where p.role in ('admin', 'super_admin');
  return new;
end;
$$;

drop trigger if exists notify_independent_hire_request_trigger
  on public.ft_service_bookings;
create trigger notify_independent_hire_request_trigger
  after insert on public.ft_service_bookings
  for each row
  when (new.customer_id is not null and new.event_id is null)
  execute function public.notify_independent_hire_request();

drop policy if exists "Customers read own FT bookings" on public.ft_service_bookings;
create policy "Customers read own FT bookings"
  on public.ft_service_bookings for select
  to authenticated
  using (customer_id = (select auth.uid()));

create or replace function public.request_independent_service_booking(
  p_service_id uuid,
  p_quantity integer,
  p_start_time timestamptz,
  p_end_time timestamptz,
  p_notes text default null,
  p_idempotency_key text default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_service public.ft_services%rowtype;
  v_booking_id uuid;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '42501';
  end if;
  if p_idempotency_key is not null then
    select id into v_booking_id
    from public.ft_service_bookings
    where customer_id = auth.uid() and idempotency_key = p_idempotency_key
    limit 1;
    if v_booking_id is not null then return v_booking_id; end if;
  end if;
  select * into v_service from public.ft_services
  where id = p_service_id and is_active;
  if not found then raise exception 'Service not available' using errcode = 'P0002'; end if;
  if p_quantity is null or p_quantity < 1 or p_quantity > v_service.total_quantity
     or p_start_time is null or p_end_time is null
     or p_end_time <= p_start_time then
    raise exception 'Invalid hire request' using errcode = '22023';
  end if;
  insert into public.ft_service_bookings(
    service_id, event_id, organizer_id, customer_id, quantity, start_time,
    end_time, total_price, deposit_amount, currency, status, notes,
    booking_reference, idempotency_key
  ) values (
    p_service_id, null, null, auth.uid(), p_quantity, p_start_time, p_end_time,
    v_service.base_price * p_quantity,
    round(v_service.base_price * p_quantity * v_service.deposit_percent / 100.0, 2),
    v_service.currency, 'draft', p_notes,
    'FT-HIRE-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 10)),
    p_idempotency_key
  ) returning id into v_booking_id;
  return v_booking_id;
end;
$$;

revoke all on function public.request_independent_service_booking(
  uuid, integer, timestamptz, timestamptz, text, text
) from public, anon;
grant execute on function public.request_independent_service_booking(
  uuid, integer, timestamptz, timestamptz, text, text
) to authenticated;
