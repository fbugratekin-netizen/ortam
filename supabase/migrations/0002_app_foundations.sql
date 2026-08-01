begin;

create table if not exists public.user_blocks (
  blocker_id uuid not null references public.profiles(id) on delete cascade,
  blocked_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  constraint cannot_block_self check (blocker_id <> blocked_id)
);

create table if not exists public.device_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  token text not null unique,
  platform text not null,
  last_seen_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  title text not null,
  body text not null,
  type text not null default 'system',
  data jsonb not null default '{}'::jsonb,
  read_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.support_tickets (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  category text not null default 'general',
  subject text not null,
  body text not null,
  status text not null default 'open',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint support_body_length check (char_length(body) between 10 and 2000)
);

create table if not exists public.profile_interests (
  user_id uuid not null references public.profiles(id) on delete cascade,
  interest text not null,
  created_at timestamptz not null default now(),
  primary key (user_id, interest)
);

create index if not exists messages_conversation_created_idx
  on public.messages (conversation_id, created_at desc)
  where deleted_at is null;

create index if not exists plans_neighborhood_starts_idx
  on public.plans (neighborhood_id, starts_at)
  where status in ('active', 'full');

create index if not exists reports_status_created_idx
  on public.reports (status, created_at);

alter table public.user_blocks enable row level security;
alter table public.device_tokens enable row level security;
alter table public.notifications enable row level security;
alter table public.support_tickets enable row level security;
alter table public.profile_interests enable row level security;

create policy "users manage own blocks"
on public.user_blocks for all to authenticated
using (blocker_id = auth.uid())
with check (blocker_id = auth.uid());

create policy "users manage own device tokens"
on public.device_tokens for all to authenticated
using (user_id = auth.uid())
with check (user_id = auth.uid());

create policy "users read own notifications"
on public.notifications for select to authenticated
using (user_id = auth.uid());

create policy "users update own notifications"
on public.notifications for update to authenticated
using (user_id = auth.uid())
with check (user_id = auth.uid());

create policy "users create own support tickets"
on public.support_tickets for insert to authenticated
with check (user_id = auth.uid());

create policy "users read own support tickets"
on public.support_tickets for select to authenticated
using (user_id = auth.uid());

create policy "users manage own interests"
on public.profile_interests for all to authenticated
using (user_id = auth.uid())
with check (user_id = auth.uid());

commit;
