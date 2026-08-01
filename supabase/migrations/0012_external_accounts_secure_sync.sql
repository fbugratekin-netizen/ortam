-- ORTAM external account foundation.
-- Public account state is deliberately separated from provider credentials.

create table if not exists public.external_accounts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  provider text not null check (provider in ('spotify', 'letterboxd', 'steam')),
  external_user_id text not null,
  username text,
  profile_url text,
  avatar_url text,
  status text not null default 'connected' check (
    status in ('connected', 'syncing', 'sync_pending', 'private_profile', 'expired', 'error', 'disconnected')
  ),
  profile_visible boolean not null default true,
  matching_enabled boolean not null default true,
  position smallint not null default 0 check (position between 0 and 2),
  last_synced_at timestamptz,
  last_error_code text,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, provider),
  unique (provider, external_user_id)
);

create index if not exists external_accounts_public_index
  on public.external_accounts (user_id, position) where profile_visible;

alter table public.external_accounts enable row level security;

drop policy if exists external_accounts_read on public.external_accounts;
create policy external_accounts_read on public.external_accounts
for select to authenticated
using (user_id = auth.uid() or profile_visible);

-- Mutations are Edge Function/service-role only. This prevents a client from
-- claiming a provider identity or forging a successful synchronization.

create table if not exists public.external_account_credentials (
  account_id uuid primary key references public.external_accounts(id) on delete cascade,
  access_token text,
  refresh_token text,
  token_type text,
  scopes text[] not null default '{}',
  expires_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.external_account_credentials enable row level security;
revoke all on public.external_account_credentials from anon, authenticated;

create table if not exists public.external_auth_sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  provider text not null check (provider in ('spotify', 'steam')),
  state_hash text not null unique,
  pkce_verifier text,
  redirect_uri text not null,
  expires_at timestamptz not null default (now() + interval '10 minutes'),
  consumed_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists external_auth_sessions_expiry_index
  on public.external_auth_sessions (expires_at) where consumed_at is null;

alter table public.external_auth_sessions enable row level security;
revoke all on public.external_auth_sessions from anon, authenticated;

create or replace function public.update_my_external_account_preferences(
  account_provider text,
  new_profile_visible boolean,
  new_matching_enabled boolean,
  new_position smallint
)
returns public.external_accounts
language plpgsql
security definer
set search_path = public
as $$
declare updated public.external_accounts;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  if account_provider not in ('spotify', 'letterboxd', 'steam') then
    raise exception 'unsupported_provider';
  end if;
  if new_position not between 0 and 2 then raise exception 'invalid_position'; end if;

  update public.external_accounts
  set profile_visible = new_profile_visible,
      matching_enabled = new_matching_enabled,
      position = new_position,
      updated_at = now()
  where user_id = auth.uid() and provider = account_provider
  returning * into updated;

  if updated.id is null then raise exception 'external_account_not_found'; end if;
  return updated;
end;
$$;

revoke all on function public.update_my_external_account_preferences(text, boolean, boolean, smallint) from public;
grant execute on function public.update_my_external_account_preferences(text, boolean, boolean, smallint) to authenticated;

-- Removes stale handshakes without touching linked accounts. Schedule hourly
-- with Supabase Cron after deployment.
create or replace function public.cleanup_expired_external_auth_sessions()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare affected integer;
begin
  delete from public.external_auth_sessions
  where expires_at < now() or consumed_at < now() - interval '1 day';
  get diagnostics affected = row_count;
  return affected;
end;
$$;

revoke all on function public.cleanup_expired_external_auth_sessions() from public;
grant execute on function public.cleanup_expired_external_auth_sessions() to service_role;

-- A provider refresh must never erase data belonging to another provider.
create or replace function public.replace_external_provider_taste_items(
  target_user_id uuid,
  target_provider text,
  payload jsonb
)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare affected integer;
begin
  if target_provider not in ('spotify', 'steam') then raise exception 'unsupported_provider'; end if;
  if jsonb_typeof(payload) <> 'array' or jsonb_array_length(payload) > 300 then
    raise exception 'invalid_taste_payload';
  end if;
  if exists (
    select 1 from jsonb_array_elements(payload) item
    where item ->> 'provider' <> target_provider
       or nullif(btrim(item ->> 'external_item_id'), '') is null
       or coalesce((item ->> 'weight')::numeric, 0) <= 0
       or (target_provider = 'spotify' and item ->> 'item_type' not in ('artist', 'track', 'genre'))
       or (target_provider = 'steam' and item ->> 'item_type' not in ('game', 'game_genre'))
  ) then raise exception 'invalid_taste_item'; end if;

  delete from public.taste_items where user_id = target_user_id and provider = target_provider;
  insert into public.taste_items (user_id, provider, item_type, external_item_id, weight, metadata, source_updated_at)
  select target_user_id, target_provider, item ->> 'item_type', item ->> 'external_item_id',
    least((item ->> 'weight')::numeric, 1000), coalesce(item -> 'metadata', '{}'::jsonb), now()
  from jsonb_array_elements(payload) item;
  get diagnostics affected = row_count;
  return affected;
end;
$$;

revoke all on function public.replace_external_provider_taste_items(uuid, text, jsonb) from public;
grant execute on function public.replace_external_provider_taste_items(uuid, text, jsonb) to service_role;

alter table public.external_accounts replica identity full;
do $$
begin
  alter publication supabase_realtime add table public.external_accounts;
exception when duplicate_object then null;
end $$;
