-- Reviewed migration for the verified production contracts.
-- Do not apply to production without the owner's explicit deployment approval.

create or replace function public.admin_publish_event(p_event_id uuid)
returns public.events
language plpgsql
security definer
set search_path = public
as $$
declare
  before_event public.events%rowtype;
  after_event public.events%rowtype;
begin
  if auth.uid() is null or not public.is_active_platform_admin() then
    raise exception 'Active platform administrator required' using errcode = '42501';
  end if;

  select * into before_event
  from public.events
  where id = p_event_id
  for update;

  if not found then
    raise exception 'Event not found' using errcode = '22023';
  end if;
  if before_event.status <> 'approved' then
    raise exception 'Event must be approved before publishing' using errcode = '22023';
  end if;

  update public.events
  set status = 'published', published_at = now(), reviewed_by = auth.uid(), reviewed_at = now()
  where id = p_event_id
  returning * into after_event;

  insert into public.event_review_log(event_id, reviewer_id, action)
  values (p_event_id, auth.uid(), 'published');

  insert into public.audit_logs(actor_id, action, entity_type, entity_id, before_state, after_state)
  values (auth.uid(), 'admin_publish_event', 'event', p_event_id,
    to_jsonb(before_event), to_jsonb(after_event));

  return after_event;
end;
$$;

create or replace function public.admin_approve_and_publish_event(p_event_id uuid)
returns public.events
language plpgsql
security definer
set search_path = public
as $$
declare
  event_row public.events%rowtype;
begin
  if auth.uid() is null or not public.is_active_platform_admin() then
    raise exception 'Active platform administrator required' using errcode = '42501';
  end if;

  select * into event_row from public.events where id = p_event_id for update;
  if not found then raise exception 'Event not found' using errcode = '22023'; end if;
  if event_row.status <> 'pending_review' then
    raise exception 'Event must be pending review' using errcode = '22023';
  end if;

  update public.events
  set status = 'approved', reviewed_by = auth.uid(), reviewed_at = now()
  where id = p_event_id
  returning * into event_row;
  insert into public.event_review_log(event_id, reviewer_id, action)
  values (p_event_id, auth.uid(), 'approved');

  update public.events
  set status = 'published', published_at = now()
  where id = p_event_id
  returning * into event_row;
  insert into public.event_review_log(event_id, reviewer_id, action)
  values (p_event_id, auth.uid(), 'published');

  insert into public.audit_logs(actor_id, action, entity_type, entity_id, after_state)
  values (auth.uid(), 'admin_approve_and_publish_event', 'event', p_event_id,
    to_jsonb(event_row));
  return event_row;
end;
$$;

revoke all on function public.admin_publish_event(uuid) from public, anon;
revoke all on function public.admin_approve_and_publish_event(uuid) from public, anon;
grant execute on function public.admin_publish_event(uuid),
  public.admin_approve_and_publish_event(uuid) to authenticated;

-- Keep discovery aligned with the live events_status_check constraint.
drop policy if exists "Published events viewable by everyone" on public.events;
create policy "Published events viewable by everyone"
  on public.events for select to anon, authenticated
  using (status in ('published', 'sold_out'));
