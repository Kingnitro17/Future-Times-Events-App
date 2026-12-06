-- V6.7 REVIEW-ONLY MIGRATION
-- Do not apply to production until reviewed and tested on staging.
-- Depends on: public.profiles, public.ft_service_bookings,
-- public.ft_services, public.notifications, public.audit_logs,
-- public.is_active_platform_admin().

create sequence if not exists public.service_quotation_reference_seq;

create table if not exists public.service_quotations (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid not null references public.ft_service_bookings(id),
  quotation_reference text not null unique,
  version integer not null default 1 check (version > 0),
  status text not null default 'draft' check
    (status in ('draft','sent','accepted','declined','expired','superseded','cancelled')),
  currency text not null,
  subtotal numeric(12,2) not null default 0 check (subtotal >= 0),
  discount_total numeric(12,2) not null default 0 check (discount_total >= 0),
  delivery_total numeric(12,2) not null default 0 check (delivery_total >= 0),
  collection_total numeric(12,2) not null default 0 check (collection_total >= 0),
  setup_total numeric(12,2) not null default 0 check (setup_total >= 0),
  tax_total numeric(12,2) not null default 0 check (tax_total >= 0),
  total numeric(12,2) not null default 0 check (total >= 0),
  deposit_required numeric(12,2) not null default 0 check (deposit_required >= 0),
  expires_at timestamptz not null,
  terms text,
  created_by uuid not null references public.profiles(id),
  customer_response text check (customer_response in ('accepted','declined') or customer_response is null),
  created_at timestamptz not null default now(),
  sent_at timestamptz,
  responded_at timestamptz,
  supersedes_id uuid references public.service_quotations(id),
  unique (booking_id, version)
);

create table if not exists public.service_quotation_lines (
  id uuid primary key default gen_random_uuid(),
  quotation_id uuid not null references public.service_quotations(id) on delete cascade,
  description text not null,
  service_id uuid references public.ft_services(id),
  quantity integer not null check (quantity > 0),
  hire_duration numeric(10,2),
  pricing_model text,
  unit_price numeric(12,2) not null check (unit_price >= 0),
  discount numeric(12,2) not null default 0 check (discount >= 0),
  tax_rate numeric(7,4) not null default 0 check (tax_rate >= 0),
  line_total numeric(12,2) not null default 0 check (line_total >= 0),
  sort_order integer not null default 0
);

create index if not exists service_quotations_booking_idx
  on public.service_quotations(booking_id, version desc);
create index if not exists service_quotations_status_idx
  on public.service_quotations(status, expires_at);

alter table public.service_quotations enable row level security;
alter table public.service_quotation_lines enable row level security;

create policy "Customers read their quotations"
on public.service_quotations for select to authenticated
using (exists (select 1 from public.ft_service_bookings b
  where b.id = booking_id and b.customer_id = auth.uid()));

create policy "Admins read quotations"
on public.service_quotations for select to authenticated
using (public.is_active_platform_admin());

create policy "Customers read quotation lines"
on public.service_quotation_lines for select to authenticated
using (exists (select 1 from public.service_quotations q
  join public.ft_service_bookings b on b.id = q.booking_id
  where q.id = quotation_id and b.customer_id = auth.uid()));

create policy "Admins read quotation lines"
on public.service_quotation_lines for select to authenticated
using (public.is_active_platform_admin());

revoke insert, update, delete on public.service_quotations from authenticated;
revoke insert, update, delete on public.service_quotation_lines from authenticated;

create or replace function public.admin_create_service_quotation(
  p_booking_id uuid,
  p_currency text,
  p_expires_at timestamptz,
  p_terms text,
  p_deposit_required numeric,
  p_delivery numeric,
  p_collection numeric,
  p_setup numeric,
  p_tax numeric,
  p_lines jsonb
) returns uuid
language plpgsql security definer set search_path = public
as $$
declare
  v_id uuid;
  v_version integer;
  v_subtotal numeric(12,2);
  v_discount numeric(12,2);
  v_total numeric(12,2);
begin
  if not public.is_active_platform_admin() then
    raise exception 'Not authorized' using errcode = '42501';
  end if;
  if p_expires_at <= now() or jsonb_typeof(p_lines) <> 'array' then
    raise exception 'Invalid quotation input' using errcode = '22023';
  end if;
  if not exists (select 1 from public.ft_service_bookings where id = p_booking_id) then
    raise exception 'Booking not found' using errcode = 'P0002';
  end if;
  select coalesce(max(version), 0) + 1 into v_version
    from public.service_quotations where booking_id = p_booking_id;
  insert into public.service_quotations(
    booking_id, quotation_reference, version, currency, expires_at, terms,
    deposit_required, delivery_total, collection_total, setup_total,
    tax_total, created_by
  ) values (
    p_booking_id,
    'FT-Q-' || lpad(nextval('public.service_quotation_reference_seq')::text, 8, '0'),
    v_version, p_currency, p_expires_at, p_terms,
    greatest(coalesce(p_deposit_required, 0), 0),
    greatest(coalesce(p_delivery, 0), 0), greatest(coalesce(p_collection, 0), 0),
    greatest(coalesce(p_setup, 0), 0), greatest(coalesce(p_tax, 0), 0), auth.uid()
  ) returning id into v_id;
  insert into public.service_quotation_lines(
    quotation_id, description, service_id, quantity, hire_duration,
    pricing_model, unit_price, discount, tax_rate, line_total, sort_order
  ) select v_id, x.description, x.service_id, x.quantity, x.hire_duration,
    x.pricing_model, x.unit_price, x.discount, x.tax_rate,
    round((x.quantity * x.unit_price) - x.discount, 2), x.sort_order
  from jsonb_to_recordset(p_lines) as x(
    description text, service_id uuid, quantity integer, hire_duration numeric,
    pricing_model text, unit_price numeric, discount numeric, tax_rate numeric,
    sort_order integer
  );
  select coalesce(sum(line_total), 0), coalesce(sum(discount), 0)
    into v_subtotal, v_discount from public.service_quotation_lines where quotation_id = v_id;
  v_total := round(v_subtotal + greatest(coalesce(p_delivery,0),0) +
    greatest(coalesce(p_collection,0),0) + greatest(coalesce(p_setup,0),0) +
    greatest(coalesce(p_tax,0),0), 2);
  update public.service_quotations set subtotal = v_subtotal,
    discount_total = v_discount, total = v_total where id = v_id;
  insert into public.audit_logs(actor_id, action, entity_type, entity_id, after_state)
    values (auth.uid(), 'quotation_created', 'service_quotation', v_id,
      jsonb_build_object('booking_id', p_booking_id, 'version', v_version));
  return v_id;
end;
$$;

create or replace function public.customer_respond_service_quotation(
  p_quotation_id uuid, p_response text
) returns void language plpgsql security definer set search_path = public as $$
declare q public.service_quotations; b public.ft_service_bookings;
begin
  if p_response not in ('accepted','declined') then raise exception 'Invalid response'; end if;
  select q0.* into q from public.service_quotations q0
    join public.ft_service_bookings b0 on b0.id = q0.booking_id
    where q0.id = p_quotation_id and b0.customer_id = auth.uid() for update;
  if not found then raise exception 'Quotation not found or unauthorized' using errcode = '42501'; end if;
  if q.status <> 'sent' or q.expires_at <= now() then raise exception 'Quotation is not actionable'; end if;
  update public.service_quotations set status = p_response, customer_response = p_response, responded_at = now() where id = q.id;
  select * into b from public.ft_service_bookings where id = q.booking_id;
  insert into public.audit_logs(actor_id, action, entity_type, entity_id, before_state, after_state)
    values (auth.uid(), 'quotation_' || p_response, 'service_quotation', q.id,
      jsonb_build_object('status', q.status), jsonb_build_object('status', p_response));
  insert into public.notifications(user_id, kind, type, title, message, entity_type, entity_id, payload, dedupe_key)
    select p.id, 'quotation_' || p_response, 'quotation', 'Quotation response received',
      'A customer responded to a service quotation.', 'service_quotation', q.id,
      jsonb_build_object('booking_id', b.id), 'quotation_response:' || q.id || ':' || p_response
    from public.profiles p where p.role in ('admin','super_admin');
end;
$$;

create or replace function public.admin_send_service_quotation(p_quotation_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare q public.service_quotations; b public.ft_service_bookings;
begin
  if not public.is_active_platform_admin() then raise exception 'Not authorized' using errcode = '42501'; end if;
  select * into q from public.service_quotations where id = p_quotation_id for update;
  if not found or q.status <> 'draft' then raise exception 'Only draft quotations can be sent'; end if;
  update public.service_quotations set status = 'sent', sent_at = now() where id = q.id;
  select * into b from public.ft_service_bookings where id = q.booking_id;
  insert into public.audit_logs(actor_id, action, entity_type, entity_id, after_state)
    values (auth.uid(), 'quotation_sent', 'service_quotation', q.id,
      jsonb_build_object('booking_id', q.booking_id, 'version', q.version));
  if b.customer_id is not null then
    insert into public.notifications(user_id, kind, type, title, message, entity_type, entity_id, payload, dedupe_key)
      values (b.customer_id, 'quotation_sent', 'quotation', 'New quotation available',
        'A quotation is ready for your service hire.', 'service_quotation', q.id,
        jsonb_build_object('booking_id', q.booking_id, 'quotation_reference', q.quotation_reference),
        'quotation_sent:' || q.id);
  end if;
end;
$$;

create or replace function public.admin_search_service_bookings(
  p_limit integer default 50, p_offset integer default 0, p_status text default null,
  p_search text default null, p_from timestamptz default null, p_to timestamptz default null
) returns setof public.ft_service_bookings
language sql security definer set search_path = public as $$
  select b.* from public.ft_service_bookings b
  where public.is_active_platform_admin()
    and (p_status is null or b.status = p_status)
    and (p_search is null or b.booking_reference ilike '%' || p_search || '%' or b.notes ilike '%' || p_search || '%')
    and (p_from is null or b.start_time >= p_from)
    and (p_to is null or b.end_time <= p_to)
  order by b.created_at desc
  limit least(greatest(coalesce(p_limit, 50), 1), 100)
  offset greatest(coalesce(p_offset, 0), 0);
$$;

grant execute on function public.admin_create_service_quotation(uuid,text,timestamptz,text,numeric,numeric,numeric,numeric,numeric,jsonb) to authenticated;
grant execute on function public.customer_respond_service_quotation(uuid,text) to authenticated;
grant execute on function public.admin_send_service_quotation(uuid) to authenticated;
grant execute on function public.admin_search_service_bookings(integer,integer,text,text,timestamptz,timestamptz) to authenticated;

-- Rollback: revoke the three EXECUTE grants, drop these functions, policies,
-- indexes, tables and sequence in reverse dependency order. Do not remove
-- existing audit_logs rows or manually executed V6.2 migration history.
