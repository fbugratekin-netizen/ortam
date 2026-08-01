-- ORTAM core schema - Phase 1
-- Apply later from the Supabase SQL editor or CLI after the project is created.

create extension if not exists pgcrypto;

create type public.discovery_mode as enum ('single', 'duo', 'university', 'neighborhood');
create type public.match_status as enum ('pending', 'active', 'ended', 'cancelled');
create type public.plan_status as enum ('draft', 'active', 'full', 'completed', 'cancelled');
create type public.report_status as enum ('open', 'reviewing', 'resolved', 'rejected');

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text,
  birth_date date,
  bio text,
  city text,
  district text,
  university_id uuid,
  avatar_path text,
  verification_status text not null default 'unverified',
  is_suspended boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.neighborhoods (
  id uuid primary key default gen_random_uuid(),
  city text not null,
  district text not null,
  name text not null,
  slug text not null unique,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.universities (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  city text not null,
  email_domain text,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

alter table public.profiles
  add constraint profiles_university_id_fkey
  foreign key (university_id) references public.universities(id) on delete set null;

create table public.discovery_preferences (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  mode public.discovery_mode not null default 'single',
  purpose text,
  min_age smallint not null default 18,
  max_age smallint not null default 28,
  max_distance_km smallint not null default 8,
  verified_only boolean not null default true,
  updated_at timestamptz not null default now(),
  constraint valid_age_range check (min_age >= 18 and max_age >= min_age),
  constraint valid_distance check (max_distance_km between 1 and 100)
);

create table public.duo_lobbies (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles(id) on delete cascade,
  invite_code text not null unique,
  purpose text,
  district text,
  status text not null default 'waiting',
  expires_at timestamptz not null default (now() + interval '24 hours'),
  created_at timestamptz not null default now()
);

create table public.duo_lobby_members (
  lobby_id uuid not null references public.duo_lobbies(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (lobby_id, user_id)
);

create table public.matches (
  id uuid primary key default gen_random_uuid(),
  mode public.discovery_mode not null,
  status public.match_status not null default 'pending',
  district text,
  expires_at timestamptz,
  created_at timestamptz not null default now()
);

create table public.match_members (
  match_id uuid not null references public.matches(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (match_id, user_id)
);

create table public.conversations (
  id uuid primary key default gen_random_uuid(),
  match_id uuid references public.matches(id) on delete set null,
  type public.discovery_mode not null,
  title text,
  created_at timestamptz not null default now(),
  closed_at timestamptz
);

create table public.conversation_members (
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  joined_at timestamptz not null default now(),
  last_read_at timestamptz,
  primary key (conversation_id, user_id)
);

create table public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  body text not null,
  reply_to_id uuid references public.messages(id) on delete set null,
  created_at timestamptz not null default now(),
  edited_at timestamptz,
  deleted_at timestamptz,
  constraint message_body_length check (char_length(body) between 1 and 2000)
);

create table public.plans (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles(id) on delete cascade,
  neighborhood_id uuid references public.neighborhoods(id) on delete set null,
  title text not null,
  description text,
  category text not null,
  venue_name text,
  starts_at timestamptz not null,
  capacity smallint not null default 4,
  status public.plan_status not null default 'active',
  is_sponsored boolean not null default false,
  created_at timestamptz not null default now(),
  constraint plan_capacity check (capacity between 2 and 30)
);

create table public.plan_members (
  plan_id uuid not null references public.plans(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'requested',
  joined_at timestamptz not null default now(),
  primary key (plan_id, user_id)
);

create table public.university_memberships (
  university_id uuid not null references public.universities(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  verification_status text not null default 'pending',
  verified_at timestamptz,
  created_at timestamptz not null default now(),
  primary key (university_id, user_id)
);

create table public.campus_posts (
  id uuid primary key default gen_random_uuid(),
  university_id uuid not null references public.universities(id) on delete cascade,
  author_id uuid not null references public.profiles(id) on delete cascade,
  body text not null,
  location_label text,
  created_at timestamptz not null default now(),
  deleted_at timestamptz,
  constraint campus_post_length check (char_length(body) between 1 and 1000)
);

create table public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  target_user_id uuid references public.profiles(id) on delete set null,
  target_type text not null,
  target_id uuid,
  reason text not null,
  details text,
  status public.report_status not null default 'open',
  created_at timestamptz not null default now(),
  resolved_at timestamptz
);

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer set search_path = public
as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, coalesce(new.raw_user_meta_data ->> 'display_name', ''))
  on conflict (id) do nothing;
  return new;
end;
$$;

create trigger on_auth_user_created
after insert on auth.users
for each row execute procedure public.handle_new_user();

create or replace function public.is_conversation_member(target_conversation_id uuid)
returns boolean
language sql
stable
security definer set search_path = public
as $$
  select exists (
    select 1 from public.conversation_members
    where conversation_id = target_conversation_id
      and user_id = auth.uid()
  );
$$;

create or replace function public.is_match_member(target_match_id uuid)
returns boolean
language sql
stable
security definer set search_path = public
as $$
  select exists (
    select 1 from public.match_members
    where match_id = target_match_id
      and user_id = auth.uid()
  );
$$;

alter table public.profiles enable row level security;
alter table public.neighborhoods enable row level security;
alter table public.universities enable row level security;
alter table public.discovery_preferences enable row level security;
alter table public.duo_lobbies enable row level security;
alter table public.duo_lobby_members enable row level security;
alter table public.matches enable row level security;
alter table public.match_members enable row level security;
alter table public.conversations enable row level security;
alter table public.conversation_members enable row level security;
alter table public.messages enable row level security;
alter table public.plans enable row level security;
alter table public.plan_members enable row level security;
alter table public.university_memberships enable row level security;
alter table public.campus_posts enable row level security;
alter table public.reports enable row level security;

create policy "authenticated users can view profiles"
on public.profiles for select to authenticated
using (not is_suspended);

create policy "users update own profile"
on public.profiles for update to authenticated
using (id = auth.uid()) with check (id = auth.uid());

create policy "authenticated users read neighborhoods"
on public.neighborhoods for select to authenticated
using (is_active);

create policy "authenticated users read universities"
on public.universities for select to authenticated
using (is_active);

create policy "users manage own preferences"
on public.discovery_preferences for all to authenticated
using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy "users create duo lobbies"
on public.duo_lobbies for insert to authenticated
with check (owner_id = auth.uid());

create policy "lobby owner and members read lobby"
on public.duo_lobbies for select to authenticated
using (
  owner_id = auth.uid() or exists (
    select 1 from public.duo_lobby_members m
    where m.lobby_id = id and m.user_id = auth.uid()
  )
);

create policy "lobby owner updates lobby"
on public.duo_lobbies for update to authenticated
using (owner_id = auth.uid()) with check (owner_id = auth.uid());

create policy "users manage own lobby membership"
on public.duo_lobby_members for all to authenticated
using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy "members read matches"
on public.matches for select to authenticated
using (public.is_match_member(id));

create policy "users read own match memberships"
on public.match_members for select to authenticated
using (user_id = auth.uid());

create policy "members read conversations"
on public.conversations for select to authenticated
using (public.is_conversation_member(id));

create policy "users read own conversation memberships"
on public.conversation_members for select to authenticated
using (user_id = auth.uid());

create policy "members read messages"
on public.messages for select to authenticated
using (public.is_conversation_member(conversation_id));

create policy "members send own messages"
on public.messages for insert to authenticated
with check (
  sender_id = auth.uid()
  and public.is_conversation_member(conversation_id)
);

create policy "senders soft edit own messages"
on public.messages for update to authenticated
using (sender_id = auth.uid()) with check (sender_id = auth.uid());

create policy "authenticated users read active plans"
on public.plans for select to authenticated
using (status in ('active', 'full'));

create policy "users create own plans"
on public.plans for insert to authenticated
with check (owner_id = auth.uid());

create policy "owners update own plans"
on public.plans for update to authenticated
using (owner_id = auth.uid()) with check (owner_id = auth.uid());

create policy "users manage own plan membership"
on public.plan_members for all to authenticated
using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy "members read own university memberships"
on public.university_memberships for select to authenticated
using (user_id = auth.uid());

create policy "users request university membership"
on public.university_memberships for insert to authenticated
with check (user_id = auth.uid());

create policy "verified university members read campus posts"
on public.campus_posts for select to authenticated
using (
  deleted_at is null and exists (
    select 1 from public.university_memberships m
    where m.university_id = campus_posts.university_id
      and m.user_id = auth.uid()
      and m.verification_status = 'verified'
  )
);

create policy "verified university members create campus posts"
on public.campus_posts for insert to authenticated
with check (
  author_id = auth.uid() and exists (
    select 1 from public.university_memberships m
    where m.university_id = campus_posts.university_id
      and m.user_id = auth.uid()
      and m.verification_status = 'verified'
  )
);

create policy "users create reports"
on public.reports for insert to authenticated
with check (reporter_id = auth.uid());

create policy "users read own reports"
on public.reports for select to authenticated
using (reporter_id = auth.uid());

create index messages_conversation_created_idx on public.messages (conversation_id, created_at desc);
create index plans_neighborhood_starts_idx on public.plans (neighborhood_id, starts_at);
create index reports_status_created_idx on public.reports (status, created_at desc);
create index campus_posts_university_created_idx on public.campus_posts (university_id, created_at desc);
