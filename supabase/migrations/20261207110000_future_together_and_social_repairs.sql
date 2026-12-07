-- Future Together, social notification repairs and private messaging.
-- Reviewed locally against the verified production contracts; deploy only after
-- staging SQL validation and explicit production approval.

create or replace function public.send_friend_request(p_recipient_id uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_id uuid;
begin
  if auth.uid() is null or p_recipient_id is null or p_recipient_id = auth.uid()
     or not exists (select 1 from profiles where id = p_recipient_id and account_status = 'active')
     or exists (select 1 from user_blocks where
       (blocker_id = auth.uid() and blocked_id = p_recipient_id) or
       (blocker_id = p_recipient_id and blocked_id = auth.uid())) then
    raise exception 'Relationship unavailable' using errcode = '42501';
  end if;
  if exists (select 1 from friendships where user_low_id = least(auth.uid(), p_recipient_id)
             and user_high_id = greatest(auth.uid(), p_recipient_id)) then
    raise exception 'Already friends' using errcode = '23505';
  end if;
  select id into v_id from friend_requests
    where requester_id = auth.uid() and recipient_id = p_recipient_id and status = 'pending';
  if v_id is null then
    insert into friend_requests(requester_id, recipient_id) values (auth.uid(), p_recipient_id)
      returning id into v_id;
  end if;
  insert into notifications(user_id, type, kind, title, message, entity_type, entity_id, payload, dedupe_key)
  values (p_recipient_id, 'system', 'friend_request', 'New friend request',
    'You have a new friend request.', 'friend_request', v_id,
    jsonb_build_object('request_id', v_id), 'friend_request:' || v_id)
  on conflict (user_id, dedupe_key) where dedupe_key is not null do nothing;
  return v_id;
end; $$;

create or replace function public.accept_friend_request(p_request_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare r friend_requests%rowtype;
begin
  select * into r from friend_requests where id = p_request_id
    and recipient_id = auth.uid() and status = 'pending' for update;
  if not found then raise exception 'Request unavailable' using errcode = '42501'; end if;
  insert into friendships(user_low_id, user_high_id)
    values (least(r.requester_id, r.recipient_id), greatest(r.requester_id, r.recipient_id))
    on conflict do nothing;
  update friend_requests set status = 'accepted', responded_at = now() where id = r.id;
  insert into notifications(user_id, type, kind, title, message, entity_type, entity_id, payload, dedupe_key)
  values (r.requester_id, 'system', 'friend_request_accepted', 'Friend request accepted',
    'Your friend request was accepted.', 'friend_request', r.id,
    jsonb_build_object('request_id', r.id), 'friend_request_accepted:' || r.id)
  on conflict (user_id, dedupe_key) where dedupe_key is not null do nothing;
end; $$;

create or replace function public.enqueue_notification_job()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into notification_delivery_queue(notification_id, user_id, kind, payload, idempotency_key)
  values (new.id, new.user_id, coalesce(new.kind, new.type, 'system'),
    jsonb_build_object('title', new.title, 'body', coalesce(new.message, ''),
      'event_id', new.event_id, 'entity_type', new.entity_type,
      'entity_id', new.entity_id, 'kind', new.kind, 'payload', new.payload),
    'notification:' || new.id::text)
  on conflict (idempotency_key) do nothing;
  return new;
end; $$;

create table if not exists public.future_together_invitations (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events(id) on delete cascade,
  creator_id uuid not null references public.profiles(id) on delete cascade,
  invitation_type text not null check (invitation_type in ('buddy','everything_on_me','friends_together')),
  message text not null check (length(trim(message)) between 1 and 2000),
  capacity integer not null default 1 check (capacity between 1 and 2),
  tickets_covered boolean not null default false,
  food_covered boolean not null default false,
  transport_covered boolean not null default false,
  expires_at timestamptz not null,
  visibility text not null default 'discoverable' check (visibility in ('discoverable','friends','invite_only')),
  status text not null default 'open' check (status in ('open','accepted','cancelled','expired','completed')),
  created_at timestamptz not null default now()
);

create table if not exists public.future_together_responses (
  id uuid primary key default gen_random_uuid(),
  invitation_id uuid not null references public.future_together_invitations(id) on delete cascade,
  responder_id uuid not null references public.profiles(id) on delete cascade,
  message text,
  status text not null default 'interested' check (status in ('interested','accepted','declined','withdrawn')),
  created_at timestamptz not null default now(),
  responded_at timestamptz,
  unique (invitation_id, responder_id)
);

create table if not exists public.future_together_conversations (
  id uuid primary key default gen_random_uuid(),
  invitation_id uuid not null unique references public.future_together_invitations(id) on delete cascade,
  event_id uuid not null references public.events(id) on delete cascade,
  created_at timestamptz not null default now()
);

create table if not exists public.future_together_members (
  conversation_id uuid not null references public.future_together_conversations(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (conversation_id, user_id)
);

create table if not exists public.future_together_messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.future_together_conversations(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (length(trim(body)) between 1 and 4000),
  client_id text,
  created_at timestamptz not null default now(),
  unique (conversation_id, sender_id, client_id)
);

create table if not exists public.future_together_contact_shares (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.future_together_conversations(id) on delete cascade,
  sharer_id uuid not null references public.profiles(id) on delete cascade,
  phone_e164 text not null check (phone_e164 ~ '^\\+[1-9][0-9]{7,14}$'),
  consented_at timestamptz not null default now(),
  withdrawn_at timestamptz,
  unique (conversation_id, sharer_id)
);

alter table public.future_together_invitations enable row level security;
alter table public.future_together_responses enable row level security;
alter table public.future_together_conversations enable row level security;
alter table public.future_together_members enable row level security;
alter table public.future_together_messages enable row level security;
alter table public.future_together_contact_shares enable row level security;

create or replace function public.is_future_together_member(p_conversation_id uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.future_together_members
    where conversation_id = p_conversation_id and user_id = auth.uid());
$$;
revoke all on function public.is_future_together_member(uuid) from public, anon;
grant execute on function public.is_future_together_member(uuid) to authenticated;

create policy future_together_invites_read on public.future_together_invitations
  for select to authenticated using (status = 'open' or creator_id = auth.uid());
create policy future_together_invites_create on public.future_together_invitations
  for insert to authenticated with check (creator_id = auth.uid());
create policy future_together_responses_read on public.future_together_responses
  for select to authenticated using (responder_id = auth.uid() or exists
    (select 1 from future_together_invitations i where i.id = invitation_id and i.creator_id = auth.uid()));
create policy future_together_members_read on public.future_together_members
  for select to authenticated using (public.is_future_together_member(conversation_id));
create policy future_together_messages_read on public.future_together_messages
  for select to authenticated using (public.is_future_together_member(conversation_id));
create policy future_together_messages_insert on public.future_together_messages
  for insert to authenticated with check (sender_id = auth.uid() and public.is_future_together_member(conversation_id));
create policy future_together_contact_read on public.future_together_contact_shares
  for select to authenticated using (sharer_id = auth.uid() or public.is_future_together_member(conversation_id));

create or replace function public.create_future_together_invitation(
  p_event_id uuid, p_invitation_type text, p_message text, p_capacity integer default 1,
  p_tickets_covered boolean default false, p_food_covered boolean default false,
  p_transport_covered boolean default false, p_expires_at timestamptz default null,
  p_visibility text default 'discoverable') returns uuid
language plpgsql security definer set search_path = public as $$
declare v_id uuid;
begin
  if auth.uid() is null or p_expires_at is null or p_expires_at <= now() then raise exception 'Invalid invitation expiry'; end if;
  if not exists (select 1 from events where id = p_event_id and status in ('published','sold_out')) then raise exception 'Event unavailable'; end if;
  insert into future_together_invitations(event_id, creator_id, invitation_type, message, capacity, tickets_covered, food_covered, transport_covered, expires_at, visibility)
    values (p_event_id, auth.uid(), p_invitation_type, p_message, p_capacity, p_tickets_covered, p_food_covered, p_transport_covered, p_expires_at, p_visibility)
    returning id into v_id;
  return v_id;
end; $$;

create or replace function public.respond_future_together(p_invitation_id uuid, p_message text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_id uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  insert into future_together_responses(invitation_id, responder_id, message)
    values (p_invitation_id, auth.uid(), p_message)
    on conflict (invitation_id, responder_id) do update set status = 'interested', message = excluded.message, responded_at = null
    returning id into v_id;
  return v_id;
end; $$;

create index if not exists future_together_invites_event_status_idx on public.future_together_invitations(event_id, status, expires_at);
create index if not exists future_together_messages_conversation_idx on public.future_together_messages(conversation_id, created_at desc);

revoke all on function public.create_future_together_invitation(uuid,text,text,integer,boolean,boolean,boolean,timestamptz,text) from public, anon;
revoke all on function public.respond_future_together(uuid,text) from public, anon;
grant execute on function public.create_future_together_invitation(uuid,text,text,integer,boolean,boolean,boolean,timestamptz,text), public.respond_future_together(uuid,text) to authenticated;

create or replace function public.accept_future_together_response(p_response_id uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_response future_together_responses%rowtype;
  v_invite future_together_invitations%rowtype;
  v_conversation uuid;
  v_taken integer;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select r.* into v_response from future_together_responses r
    join future_together_invitations i on i.id = r.invitation_id
    where r.id = p_response_id and i.creator_id = auth.uid() and r.status = 'interested'
    for update;
  if not found then raise exception 'Response unavailable' using errcode = '42501'; end if;
  select * into v_invite from future_together_invitations where id = v_response.invitation_id for update;
  if v_invite.status <> 'open' or v_invite.expires_at <= now() then raise exception 'Invitation is no longer available'; end if;
  if exists (select 1 from user_blocks where (blocker_id = auth.uid() and blocked_id = v_response.responder_id)
      or (blocker_id = v_response.responder_id and blocked_id = auth.uid())) then raise exception 'Relationship unavailable' using errcode = '42501'; end if;
  select count(*) into v_taken from future_together_responses where invitation_id = v_invite.id and status = 'accepted';
  if v_taken >= v_invite.capacity then raise exception 'Invitation capacity reached' using errcode = '22023'; end if;
  update future_together_responses set status = 'accepted', responded_at = now() where id = v_response.id;
  update future_together_invitations set status = case when v_taken + 1 >= capacity then 'accepted' else status end where id = v_invite.id;
  insert into future_together_conversations(invitation_id, event_id) values (v_invite.id, v_invite.event_id)
    on conflict (invitation_id) do update set event_id = excluded.event_id returning id into v_conversation;
  insert into future_together_members(conversation_id, user_id) values (v_conversation, auth.uid()), (v_conversation, v_response.responder_id) on conflict do nothing;
  insert into notifications(user_id, type, kind, title, message, event_id, entity_type, entity_id, payload, dedupe_key)
  values (v_response.responder_id, 'system', 'future_together_accepted', 'Invitation accepted', 'Your Future Together invitation was accepted.', v_invite.event_id, 'future_together_invitation', v_invite.id, jsonb_build_object('conversation_id', v_conversation), 'future_together_accepted:' || v_response.id)
  on conflict (user_id, dedupe_key) where dedupe_key is not null do nothing;
  return v_conversation;
end; $$;

create or replace function public.decline_future_together_response(p_response_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  update future_together_responses r set status = 'declined', responded_at = now()
  where r.id = p_response_id and r.status = 'interested' and exists
    (select 1 from future_together_invitations i where i.id = r.invitation_id and i.creator_id = auth.uid());
  if not found then raise exception 'Response unavailable' using errcode = '42501'; end if;
end; $$;

create or replace function public.cancel_future_together_invitation(p_invitation_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  update future_together_invitations set status = 'cancelled' where id = p_invitation_id and creator_id = auth.uid() and status = 'open';
  if not found then raise exception 'Invitation unavailable' using errcode = '42501'; end if;
end; $$;

create or replace function public.withdraw_future_together_response(p_invitation_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  update future_together_responses set status = 'withdrawn', responded_at = now()
    where invitation_id = p_invitation_id and responder_id = auth.uid() and status in ('interested','accepted');
  if not found then raise exception 'Response unavailable' using errcode = '42501'; end if;
end; $$;

revoke all on function public.accept_future_together_response(uuid), public.decline_future_together_response(uuid), public.cancel_future_together_invitation(uuid), public.withdraw_future_together_response(uuid) from public, anon;
grant execute on function public.accept_future_together_response(uuid), public.decline_future_together_response(uuid), public.cancel_future_together_invitation(uuid), public.withdraw_future_together_response(uuid) to authenticated;

alter table public.future_together_messages add column if not exists read_at timestamptz;
create table if not exists public.future_together_blocks (
  blocker_id uuid not null references public.profiles(id) on delete cascade,
  blocked_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);
create table if not exists public.future_together_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  conversation_id uuid not null references public.future_together_conversations(id) on delete cascade,
  reason text not null check (length(trim(reason)) between 1 and 500),
  created_at timestamptz not null default now()
);
alter table public.future_together_blocks enable row level security;
alter table public.future_together_reports enable row level security;
create policy future_together_blocks_owner on public.future_together_blocks for all to authenticated using (blocker_id = auth.uid()) with check (blocker_id = auth.uid());
create policy future_together_reports_owner on public.future_together_reports for insert to authenticated with check (reporter_id = auth.uid() and public.is_future_together_member(conversation_id));

create or replace function public.mark_future_together_messages_read(p_conversation_id uuid)
returns void language sql security definer set search_path = public as $$
  update public.future_together_messages set read_at = coalesce(read_at, now())
  where conversation_id = p_conversation_id and sender_id <> auth.uid()
    and public.is_future_together_member(p_conversation_id);
$$;
create or replace function public.block_future_together_user(p_user_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or p_user_id = auth.uid() then raise exception 'Invalid block'; end if;
  insert into public.future_together_blocks(blocker_id, blocked_id) values (auth.uid(), p_user_id) on conflict do nothing;
  delete from public.future_together_members m using public.future_together_members other
    where m.user_id = p_user_id and other.user_id = auth.uid() and m.conversation_id = other.conversation_id;
end; $$;
create or replace function public.report_future_together_conversation(p_conversation_id uuid, p_reason text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_id uuid;
begin
  if not public.is_future_together_member(p_conversation_id) then raise exception 'Conversation unavailable' using errcode = '42501'; end if;
  insert into public.future_together_reports(reporter_id, conversation_id, reason) values (auth.uid(), p_conversation_id, p_reason) returning id into v_id;
  return v_id;
end; $$;
revoke all on function public.mark_future_together_messages_read(uuid), public.block_future_together_user(uuid), public.report_future_together_conversation(uuid,text) from public, anon;
grant execute on function public.mark_future_together_messages_read(uuid), public.block_future_together_user(uuid), public.report_future_together_conversation(uuid,text) to authenticated;

create or replace function public.notify_new_follower()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.follower_id is distinct from new.following_id then
    insert into public.notifications(user_id, type, kind, title, message, entity_type, entity_id, payload, dedupe_key)
    values (new.following_id, 'system', 'new_follower', 'New follower', 'Someone followed you.', 'user_follow', new.follower_id,
      jsonb_build_object('follower_id', new.follower_id, 'target_type', new.target_type),
      'new_follower:' || new.follower_id || ':' || new.following_id || ':' || new.target_type)
    on conflict (user_id, dedupe_key) where dedupe_key is not null do nothing;
  end if;
  return new;
end; $$;
drop trigger if exists notify_new_follower on public.user_follows;
create trigger notify_new_follower after insert on public.user_follows
for each row execute function public.notify_new_follower();

do $$
begin
  alter publication supabase_realtime add table public.future_together_invitations;
  alter publication supabase_realtime add table public.future_together_responses;
  alter publication supabase_realtime add table public.future_together_conversations;
  alter publication supabase_realtime add table public.future_together_members;
  alter publication supabase_realtime add table public.future_together_messages;
exception when duplicate_object then null;
end $$;
