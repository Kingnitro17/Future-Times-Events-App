-- V6.2 proposal: mutual friendships and blocks.
-- REVIEW/VERIFY IN STAGING BEFORE PRODUCTION. Not applied by Codex.

alter table public.notifications
  add column if not exists kind text,
  add column if not exists entity_type text,
  add column if not exists entity_id uuid,
  add column if not exists payload jsonb not null default '{}'::jsonb,
  add column if not exists dedupe_key text;

create unique index if not exists notifications_dedupe_uidx
  on public.notifications(user_id, dedupe_key)
  where dedupe_key is not null;

create table if not exists public.friend_requests (
  id uuid primary key default gen_random_uuid(),
  requester_id uuid not null references public.profiles(id) on delete cascade,
  recipient_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'pending'
    check (status in ('pending','accepted','declined','cancelled')),
  created_at timestamptz not null default now(),
  responded_at timestamptz,
  constraint friend_requests_not_self check (requester_id <> recipient_id)
);

create unique index if not exists friend_requests_pending_uidx
  on public.friend_requests(requester_id, recipient_id)
  where status = 'pending';

create table if not exists public.friendships (
  user_low_id uuid not null references public.profiles(id) on delete cascade,
  user_high_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_low_id, user_high_id),
  constraint friendships_ordered check (user_low_id < user_high_id)
);

alter table public.friend_requests enable row level security;
alter table public.friendships enable row level security;

create policy "Users read their friend requests"
  on public.friend_requests for select to authenticated
  using ((select auth.uid()) in (requester_id, recipient_id));
create policy "Users read their friendships"
  on public.friendships for select to authenticated
  using ((select auth.uid()) in (user_low_id, user_high_id));

create or replace function public.send_friend_request(p_recipient_id uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_id uuid;
begin
  if auth.uid() is null or p_recipient_id is null
     or p_recipient_id = auth.uid() then
    raise exception 'Invalid friend request' using errcode = '22023';
  end if;
  if exists (select 1 from public.user_blocks
             where (blocker_id = auth.uid() and blocked_id = p_recipient_id)
                or (blocker_id = p_recipient_id and blocked_id = auth.uid())) then
    raise exception 'Relationship unavailable' using errcode = '42501';
  end if;
  if exists (select 1 from public.friendships
             where user_low_id = least(auth.uid(), p_recipient_id)
               and user_high_id = greatest(auth.uid(), p_recipient_id)) then
    raise exception 'Already friends' using errcode = '23505';
  end if;
  insert into public.friend_requests(requester_id, recipient_id)
  values (auth.uid(), p_recipient_id)
  on conflict do nothing returning id into v_id;
  if v_id is null then
    select id into v_id from public.friend_requests
    where requester_id = auth.uid() and recipient_id = p_recipient_id
      and status = 'pending';
  end if;
  insert into public.notifications(user_id, kind, type, title, message,
    entity_type, entity_id, payload, dedupe_key)
  values (p_recipient_id, 'friend_request', 'friend_request',
    'New friend request', 'You have a new friend request.',
    'friend_request', v_id, jsonb_build_object('request_id', v_id),
    'friend_request:' || v_id)
  on conflict (user_id, dedupe_key) do nothing;
  return v_id;
end;
$$;

create or replace function public.accept_friend_request(p_request_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v_request public.friend_requests%rowtype;
begin
  select * into v_request from public.friend_requests
  where id = p_request_id and recipient_id = auth.uid()
    and status = 'pending' for update;
  if not found then raise exception 'Request unavailable' using errcode = '42501'; end if;
  insert into public.friendships(user_low_id, user_high_id)
  values (least(v_request.requester_id, v_request.recipient_id),
          greatest(v_request.requester_id, v_request.recipient_id))
  on conflict do nothing;
  update public.friend_requests set status = 'accepted', responded_at = now()
  where id = p_request_id;
end;
$$;

create or replace function public.decline_friend_request(p_request_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  update public.friend_requests set status = 'declined', responded_at = now()
  where id = p_request_id and recipient_id = auth.uid() and status = 'pending';
  if not found then raise exception 'Request unavailable' using errcode = '42501'; end if;
end;
$$;

create or replace function public.cancel_friend_request(p_request_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  update public.friend_requests set status = 'cancelled', responded_at = now()
  where id = p_request_id and requester_id = auth.uid() and status = 'pending';
  if not found then raise exception 'Request unavailable' using errcode = '42501'; end if;
end;
$$;

revoke all on function public.send_friend_request(uuid) from public, anon;
revoke all on function public.accept_friend_request(uuid) from public, anon;
revoke all on function public.decline_friend_request(uuid) from public, anon;
revoke all on function public.cancel_friend_request(uuid) from public, anon;
grant execute on function public.send_friend_request(uuid),
  public.accept_friend_request(uuid), public.decline_friend_request(uuid),
  public.cancel_friend_request(uuid) to authenticated;
