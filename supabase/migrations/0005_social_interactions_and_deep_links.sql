begin;

-- Message delivery/read state and per-user deletion.
alter table public.messages
  add column if not exists delivered_at timestamptz,
  add column if not exists read_at timestamptz,
  add column if not exists deleted_for_everyone_at timestamptz;

alter table public.conversation_members
  add column if not exists presence_visible boolean not null default true,
  add column if not exists rejoined_at timestamptz;

create table if not exists public.message_user_hides (
  message_id uuid not null references public.messages(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  hidden_at timestamptz not null default now(),
  primary key (message_id, user_id)
);

-- Shareable Duo invitations. The token is the deep-link identifier.
create table if not exists public.duo_invites (
  id uuid primary key default gen_random_uuid(),
  lobby_id uuid not null references public.duo_lobbies(id) on delete cascade,
  inviter_id uuid not null references public.profiles(id) on delete cascade,
  invite_token text not null unique,
  accepted_by uuid references public.profiles(id) on delete set null,
  status text not null default 'pending'
    check (status in ('pending', 'accepted', 'expired', 'revoked')),
  expires_at timestamptz not null default (now() + interval '24 hours'),
  accepted_at timestamptz,
  created_at timestamptz not null default now()
);

-- Friend code / link and accepted friendships.
create table if not exists public.friend_invites (
  id uuid primary key default gen_random_uuid(),
  inviter_id uuid not null references public.profiles(id) on delete cascade,
  invite_token text not null unique,
  accepted_by uuid references public.profiles(id) on delete set null,
  status text not null default 'pending'
    check (status in ('pending', 'accepted', 'expired', 'revoked')),
  expires_at timestamptz not null default (now() + interval '30 days'),
  accepted_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.friendships (
  user_id uuid not null references public.profiles(id) on delete cascade,
  friend_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, friend_id),
  constraint friendships_not_self check (user_id <> friend_id)
);

-- Campus feed interactions.
create table if not exists public.campus_post_comments (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.campus_posts(id) on delete cascade,
  author_id uuid not null references public.profiles(id) on delete cascade,
  body text not null,
  created_at timestamptz not null default now(),
  deleted_at timestamptz,
  constraint campus_comment_length check (char_length(body) between 1 and 1000)
);

create table if not exists public.campus_post_likes (
  post_id uuid not null references public.campus_posts(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (post_id, user_id)
);

-- City events and sponsored businesses.
create table if not exists public.businesses (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid references public.profiles(id) on delete set null,
  name text not null,
  city text not null,
  district text,
  address_text text,
  verification_status text not null default 'pending',
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.city_events (
  id uuid primary key default gen_random_uuid(),
  business_id uuid references public.businesses(id) on delete set null,
  created_by uuid references public.profiles(id) on delete set null,
  title text not null,
  description text,
  city text not null,
  district text,
  venue_name text,
  starts_at timestamptz not null,
  ends_at timestamptz,
  category text,
  status text not null default 'published'
    check (status in ('draft', 'published', 'cancelled', 'completed')),
  is_sponsored boolean not null default false,
  sponsorship_starts_at timestamptz,
  sponsorship_ends_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists messages_conversation_created_idx
  on public.messages (conversation_id, created_at);
create index if not exists duo_invites_token_idx
  on public.duo_invites (invite_token);
create index if not exists friend_invites_token_idx
  on public.friend_invites (invite_token);
create index if not exists campus_post_comments_post_idx
  on public.campus_post_comments (post_id, created_at);
create index if not exists city_events_city_starts_idx
  on public.city_events (city, starts_at)
  where status = 'published';

alter table public.message_user_hides enable row level security;
alter table public.duo_invites enable row level security;
alter table public.friend_invites enable row level security;
alter table public.friendships enable row level security;
alter table public.campus_post_comments enable row level security;
alter table public.campus_post_likes enable row level security;
alter table public.businesses enable row level security;
alter table public.city_events enable row level security;

create policy "users manage own hidden messages"
on public.message_user_hides for all to authenticated
using (user_id = auth.uid())
with check (
  user_id = auth.uid()
  and exists (
    select 1
    from public.messages m
    where m.id = message_user_hides.message_id
      and public.is_conversation_member(m.conversation_id)
  )
);

create policy "inviter and accepter read duo invite"
on public.duo_invites for select to authenticated
using (inviter_id = auth.uid() or accepted_by = auth.uid());

create policy "users create own duo invite"
on public.duo_invites for insert to authenticated
with check (inviter_id = auth.uid());

create policy "invite receiver accepts pending duo invite"
on public.duo_invites for update to authenticated
using (
  status = 'pending'
  and expires_at > now()
  and (inviter_id = auth.uid() or accepted_by is null)
)
with check (
  inviter_id = auth.uid() or accepted_by = auth.uid()
);

create policy "inviter and accepter read friend invite"
on public.friend_invites for select to authenticated
using (inviter_id = auth.uid() or accepted_by = auth.uid());

create policy "users create own friend invite"
on public.friend_invites for insert to authenticated
with check (inviter_id = auth.uid());

create policy "invite receiver accepts friend invite"
on public.friend_invites for update to authenticated
using (status = 'pending' and expires_at > now())
with check (inviter_id = auth.uid() or accepted_by = auth.uid());

create policy "users read own friendships"
on public.friendships for select to authenticated
using (user_id = auth.uid() or friend_id = auth.uid());

create policy "users create own friendship edge"
on public.friendships for insert to authenticated
with check (user_id = auth.uid());

create policy "users delete own friendship edge"
on public.friendships for delete to authenticated
using (user_id = auth.uid());

create policy "verified students read campus comments"
on public.campus_post_comments for select to authenticated
using (
  deleted_at is null
  and exists (
    select 1
    from public.campus_posts p
    join public.university_memberships membership
      on membership.university_id = p.university_id
    where p.id = campus_post_comments.post_id
      and membership.user_id = auth.uid()
      and membership.verification_status = 'verified'
  )
);

create policy "verified students create own campus comments"
on public.campus_post_comments for insert to authenticated
with check (
  author_id = auth.uid()
  and exists (
    select 1
    from public.campus_posts p
    join public.university_memberships membership
      on membership.university_id = p.university_id
    where p.id = campus_post_comments.post_id
      and membership.user_id = auth.uid()
      and membership.verification_status = 'verified'
  )
);

create policy "authors soft delete own campus comments"
on public.campus_post_comments for update to authenticated
using (author_id = auth.uid())
with check (author_id = auth.uid());

create policy "verified students read campus likes"
on public.campus_post_likes for select to authenticated
using (
  exists (
    select 1
    from public.campus_posts p
    join public.university_memberships membership
      on membership.university_id = p.university_id
    where p.id = campus_post_likes.post_id
      and membership.user_id = auth.uid()
      and membership.verification_status = 'verified'
  )
);

create policy "users manage own campus likes"
on public.campus_post_likes for all to authenticated
using (user_id = auth.uid())
with check (user_id = auth.uid());

create policy "authenticated users read active businesses"
on public.businesses for select to authenticated
using (is_active and verification_status = 'verified');

create policy "authenticated users read published events"
on public.city_events for select to authenticated
using (status = 'published');

-- Presence must disappear immediately after leaving a room.
create or replace function public.leave_conversation(target_conversation_id uuid)
returns void
language plpgsql
security definer set search_path = public
as $$
begin
  update public.conversation_members
  set left_at = now(),
      presence_visible = false
  where conversation_id = target_conversation_id
    and user_id = auth.uid();
end;
$$;

create or replace function public.rejoin_conversation(target_conversation_id uuid)
returns void
language plpgsql
security definer set search_path = public
as $$
begin
  update public.conversation_members
  set left_at = null,
      hidden_at = null,
      rejoined_at = now(),
      presence_visible = true
  where conversation_id = target_conversation_id
    and user_id = auth.uid();
end;
$$;

commit;
