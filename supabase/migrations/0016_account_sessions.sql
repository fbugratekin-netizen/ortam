create table if not exists public.account_sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  auth_session_id uuid not null,
  device_id uuid not null,
  device_label text not null check (char_length(device_label) between 1 and 80),
  platform text not null check (platform in ('android', 'ios', 'web', 'windows', 'macos', 'linux', 'unknown')),
  last_seen_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  revoked_at timestamptz,
  unique (user_id, auth_session_id),
  unique (user_id, device_id, auth_session_id)
);
alter table public.account_sessions enable row level security;
create policy account_sessions_own_read on public.account_sessions
for select to authenticated using (user_id = auth.uid());
alter table public.account_sessions replica identity full;

