begin;

-- Bilateral friendship requests. A friendship is never created merely by
-- searching for a user or opening an invite link.
create table if not exists public.friend_requests (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null references public.profiles(id) on delete cascade,
  receiver_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'pending'
    check (status in ('pending', 'accepted', 'declined', 'cancelled')),
  created_at timestamptz not null default now(),
  responded_at timestamptz,
  constraint friend_request_not_self check (sender_id <> receiver_id)
);

create unique index if not exists friend_requests_one_pending_pair_idx
  on public.friend_requests (
    least(sender_id, receiver_id),
    greatest(sender_id, receiver_id)
  )
  where status = 'pending';

create index if not exists friend_requests_receiver_status_idx
  on public.friend_requests (receiver_id, status, created_at desc);

alter table public.friend_requests enable row level security;

create policy "participants read friend requests"
on public.friend_requests for select to authenticated
using (sender_id = auth.uid() or receiver_id = auth.uid());

create policy "users send own friend requests"
on public.friend_requests for insert to authenticated
with check (sender_id = auth.uid() and receiver_id <> auth.uid());

create policy "senders cancel pending requests"
on public.friend_requests for update to authenticated
using (sender_id = auth.uid() and status = 'pending')
with check (sender_id = auth.uid() and status = 'cancelled');

create or replace function public.respond_friend_request(
  target_request_id uuid,
  accept_request boolean
)
returns public.friend_requests
language plpgsql
security definer
set search_path = public
as $$
declare
  target public.friend_requests;
begin
  select * into target
  from public.friend_requests
  where id = target_request_id
  for update;

  if target.id is null then
    raise exception 'friend_request_not_found';
  end if;
  if target.receiver_id <> auth.uid() then
    raise exception 'friend_request_access_denied';
  end if;
  if target.status <> 'pending' then
    raise exception 'friend_request_already_resolved';
  end if;

  update public.friend_requests
  set status = case when accept_request then 'accepted' else 'declined' end,
      responded_at = now()
  where id = target_request_id
  returning * into target;

  if accept_request then
    insert into public.friendships (user_id, friend_id)
    values
      (target.sender_id, target.receiver_id),
      (target.receiver_id, target.sender_id)
    on conflict do nothing;
  end if;

  return target;
end;
$$;

grant execute on function public.respond_friend_request(uuid, boolean)
to authenticated;

-- Plan visibility and approval-based requests for plans shared to the nationwide
-- Open Community feed.
alter table public.plans
  add column if not exists visibility text not null default 'public'
    check (visibility in ('public', 'private')),
  add column if not exists shared_to_open_community_at timestamptz;

create table if not exists public.plan_join_requests (
  id uuid primary key default gen_random_uuid(),
  plan_id uuid not null references public.plans(id) on delete cascade,
  requester_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'pending'
    check (status in ('pending', 'accepted', 'declined', 'cancelled')),
  created_at timestamptz not null default now(),
  responded_at timestamptz,
  unique (plan_id, requester_id)
);

create index if not exists plan_join_requests_owner_queue_idx
  on public.plan_join_requests (plan_id, status, created_at desc);

alter table public.plan_join_requests enable row level security;

create policy "requester and plan owner read join requests"
on public.plan_join_requests for select to authenticated
using (
  requester_id = auth.uid()
  or exists (
    select 1 from public.plans plan
    where plan.id = plan_join_requests.plan_id
      and plan.owner_id = auth.uid()
  )
);

create policy "users request public shared plans"
on public.plan_join_requests for insert to authenticated
with check (
  requester_id = auth.uid()
  and exists (
    select 1 from public.plans plan
    where plan.id = plan_join_requests.plan_id
      and plan.owner_id <> auth.uid()
      and plan.visibility = 'public'
      and plan.shared_to_open_community_at is not null
      and plan.status = 'active'
  )
);

create policy "requesters cancel pending plan requests"
on public.plan_join_requests for update to authenticated
using (requester_id = auth.uid() and status = 'pending')
with check (requester_id = auth.uid() and status = 'cancelled');

create or replace function public.respond_plan_join_request(
  target_request_id uuid,
  accept_request boolean
)
returns public.plan_join_requests
language plpgsql
security definer
set search_path = public
as $$
declare
  target public.plan_join_requests;
  target_plan public.plans;
  member_count integer;
begin
  select * into target
  from public.plan_join_requests
  where id = target_request_id
  for update;

  if target.id is null then
    raise exception 'plan_join_request_not_found';
  end if;

  select * into target_plan
  from public.plans
  where id = target.plan_id
  for update;

  if target_plan.owner_id <> auth.uid() then
    raise exception 'plan_join_request_access_denied';
  end if;
  if target.status <> 'pending' then
    raise exception 'plan_join_request_already_resolved';
  end if;

  if accept_request then
    select count(*) into member_count
    from public.plan_members
    where plan_id = target.plan_id
      and status = 'accepted';

    if member_count >= target_plan.capacity then
      raise exception 'plan_capacity_full';
    end if;

    insert into public.plan_members (plan_id, user_id, status, joined_at)
    values (target.plan_id, target.requester_id, 'accepted', now())
    on conflict (plan_id, user_id) do update
    set status = 'accepted', joined_at = now();
  end if;

  update public.plan_join_requests
  set status = case when accept_request then 'accepted' else 'declined' end,
      responded_at = now()
  where id = target_request_id
  returning * into target;

  return target;
end;
$$;

grant execute on function public.respond_plan_join_request(uuid, boolean)
to authenticated;

-- Nationwide feed, intentionally separate from university-verified campus posts.
create table if not exists public.open_community_posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.profiles(id) on delete cascade,
  body text not null,
  shared_plan_id uuid references public.plans(id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint open_community_post_length check (char_length(body) between 1 and 1000)
);

create table if not exists public.open_community_post_likes (
  post_id uuid not null references public.open_community_posts(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (post_id, user_id)
);

create table if not exists public.open_community_comments (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.open_community_posts(id) on delete cascade,
  author_id uuid not null references public.profiles(id) on delete cascade,
  parent_comment_id uuid references public.open_community_comments(id) on delete cascade,
  body text not null,
  created_at timestamptz not null default now(),
  constraint open_community_comment_length check (char_length(body) between 1 and 1000)
);

create table if not exists public.open_community_comment_likes (
  comment_id uuid not null references public.open_community_comments(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (comment_id, user_id)
);

alter table public.open_community_posts enable row level security;
alter table public.open_community_post_likes enable row level security;
alter table public.open_community_comments enable row level security;
alter table public.open_community_comment_likes enable row level security;

create policy "authenticated users read open community posts"
on public.open_community_posts for select to authenticated using (true);
create policy "users create own open community posts"
on public.open_community_posts for insert to authenticated
with check (
  author_id = auth.uid()
  and (
    shared_plan_id is null
    or exists (
      select 1 from public.plans plan
      where plan.id = shared_plan_id
        and plan.owner_id = auth.uid()
        and plan.visibility = 'public'
    )
  )
);
create policy "authors delete own open community posts"
on public.open_community_posts for delete to authenticated
using (author_id = auth.uid());

create policy "authenticated users read open community post likes"
on public.open_community_post_likes for select to authenticated using (true);
create policy "users manage own open community post likes"
on public.open_community_post_likes for all to authenticated
using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy "authenticated users read open community comments"
on public.open_community_comments for select to authenticated using (true);
create policy "users create own open community comments"
on public.open_community_comments for insert to authenticated
with check (author_id = auth.uid());
create policy "authors delete own open community comments"
on public.open_community_comments for delete to authenticated
using (author_id = auth.uid());

create policy "authenticated users read open community comment likes"
on public.open_community_comment_likes for select to authenticated using (true);
create policy "users manage own open community comment likes"
on public.open_community_comment_likes for all to authenticated
using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Store-issued Plus entitlements. The client may read its own entitlement but
-- cannot grant itself paid access. Writes are reserved for service-role receipt
-- verification functions.
create table if not exists public.plus_entitlements (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  product_id text not null,
  billing_period text not null check (billing_period in ('monthly', 'yearly')),
  status text not null check (status in ('active', 'expired', 'cancelled', 'grace')),
  store text not null check (store in ('google_play', 'app_store', 'promo')),
  purchase_token_hash text,
  started_at timestamptz not null,
  expires_at timestamptz not null,
  verified_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.plus_entitlements enable row level security;
create policy "users read own Plus entitlement"
on public.plus_entitlements for select to authenticated
using (user_id = auth.uid());



-- Actionable in-app notifications are created from authoritative database
-- events. Edge Functions may additionally fan these rows out through FCM.
create or replace function public.notify_friend_request_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  sender_name text;
begin
  select display_name into sender_name
  from public.profiles
  where id = new.sender_id;

  if tg_op = 'INSERT' then
    insert into public.notifications (user_id, title, body, type, data)
    values (
      new.receiver_id,
      'Arkadaşlık isteği',
      coalesce(nullif(sender_name, ''), 'Bir kullanıcı') || ' sana arkadaşlık isteği gönderdi.',
      'friend_request',
      jsonb_build_object(
        'requestId', new.id,
        'actorUserId', new.sender_id,
        'actorName', coalesce(nullif(sender_name, ''), 'Kullanıcı'),
        'actionState', 'pending'
      )
    );
  elsif old.status = 'pending' and new.status in ('accepted', 'declined') then
    insert into public.notifications (user_id, title, body, type, data)
    values (
      new.sender_id,
      case when new.status = 'accepted'
        then 'Arkadaşlık isteğin kabul edildi'
        else 'Arkadaşlık isteğin reddedildi'
      end,
      case when new.status = 'accepted'
        then 'Artık arkadaşsınız.'
        else 'Gönderdiğin arkadaşlık isteği kabul edilmedi.'
      end,
      'friend_request_result',
      jsonb_build_object(
        'requestId', new.id,
        'actorUserId', new.receiver_id,
        'actionState', new.status
      )
    );
  end if;

  return new;
end;
$$;

drop trigger if exists friend_request_notification_trigger
on public.friend_requests;
create trigger friend_request_notification_trigger
after insert or update of status on public.friend_requests
for each row execute function public.notify_friend_request_change();

create or replace function public.notify_plan_join_request_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  requester_name text;
  plan_owner uuid;
  plan_title text;
begin
  select display_name into requester_name
  from public.profiles
  where id = new.requester_id;

  select owner_id, title into plan_owner, plan_title
  from public.plans
  where id = new.plan_id;

  if tg_op = 'INSERT' then
    insert into public.notifications (user_id, title, body, type, data)
    values (
      plan_owner,
      'Planına katılmak istiyor',
      coalesce(nullif(requester_name, ''), 'Bir kullanıcı') ||
        ', “' || plan_title || '” planına katılmak için istek gönderdi.',
      'plan_join_request',
      jsonb_build_object(
        'requestId', new.id,
        'referenceId', new.plan_id,
        'actorUserId', new.requester_id,
        'actorName', coalesce(nullif(requester_name, ''), 'Kullanıcı'),
        'actionState', 'pending'
      )
    );
  elsif old.status = 'pending' and new.status in ('accepted', 'declined') then
    insert into public.notifications (user_id, title, body, type, data)
    values (
      new.requester_id,
      case when new.status = 'accepted'
        then 'Plan katılım isteğin kabul edildi'
        else 'Plan katılım isteğin reddedildi'
      end,
      case when new.status = 'accepted'
        then '“' || plan_title || '” planına katılabilirsin.'
        else '“' || plan_title || '” planına gönderdiğin istek kabul edilmedi.'
      end,
      'plan_join_request_result',
      jsonb_build_object(
        'requestId', new.id,
        'referenceId', new.plan_id,
        'actionState', new.status,
        'actionRoute', '/plan/' || new.plan_id::text
      )
    );
  end if;

  return new;
end;
$$;

drop trigger if exists plan_join_request_notification_trigger
on public.plan_join_requests;
create trigger plan_join_request_notification_trigger
after insert or update of status on public.plan_join_requests
for each row execute function public.notify_plan_join_request_change();

-- Cross-device updates for requests, community posts and entitlements.
do $$
declare
  target_table text;
begin
  if exists (
    select 1 from pg_publication where pubname = 'supabase_realtime'
  ) then
    foreach target_table in array array[
      'friend_requests',
      'plan_join_requests',
      'open_community_posts',
      'open_community_post_likes',
      'open_community_comments',
      'open_community_comment_likes',
      'plus_entitlements'
    ]
    loop
      if not exists (
        select 1
        from pg_publication_tables
        where pubname = 'supabase_realtime'
          and schemaname = 'public'
          and tablename = target_table
      ) then
        execute format(
          'alter publication supabase_realtime add table public.%I',
          target_table
        );
      end if;
    end loop;
  end if;
end;
$$;

alter table public.friend_requests replica identity full;
alter table public.plan_join_requests replica identity full;
alter table public.plus_entitlements replica identity full;

commit;
