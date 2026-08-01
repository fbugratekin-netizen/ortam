-- Plus-controlled settings are server-authoritative.

drop policy if exists taste_preferences_own on public.taste_matching_preferences;
create policy taste_preferences_own_read
on public.taste_matching_preferences for select to authenticated
using (user_id = auth.uid());

create or replace function public.update_my_taste_matching_preferences(
  new_enabled boolean,
  new_spotify_enabled boolean,
  new_movies_enabled boolean,
  new_games_enabled boolean,
  new_minimum_score smallint
)
returns public.taste_matching_preferences
language plpgsql
security definer
set search_path = public
as $$
declare updated public.taste_matching_preferences;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  if not public.has_active_plus(auth.uid()) then raise exception 'plus_required'; end if;
  if new_minimum_score not between 40 and 95 then raise exception 'invalid_minimum_score'; end if;
  if new_enabled and not (new_spotify_enabled or new_movies_enabled or new_games_enabled) then
    raise exception 'taste_source_required';
  end if;
  insert into public.taste_matching_preferences (
    user_id, enabled, spotify_enabled, movies_enabled, games_enabled,
    minimum_score, updated_at
  ) values (
    auth.uid(), new_enabled, new_spotify_enabled, new_movies_enabled,
    new_games_enabled, new_minimum_score, now()
  )
  on conflict (user_id) do update set
    enabled = excluded.enabled,
    spotify_enabled = excluded.spotify_enabled,
    movies_enabled = excluded.movies_enabled,
    games_enabled = excluded.games_enabled,
    minimum_score = excluded.minimum_score,
    updated_at = now()
  returning * into updated;
  return updated;
end;
$$;

revoke all on function public.update_my_taste_matching_preferences(boolean, boolean, boolean, boolean, smallint) from public;
grant execute on function public.update_my_taste_matching_preferences(boolean, boolean, boolean, boolean, smallint) to authenticated;

create unique index if not exists plus_entitlements_purchase_token_unique
on public.plus_entitlements (purchase_token_hash)
where purchase_token_hash is not null;

create table if not exists public.plus_purchase_credentials (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  store text not null check (store in ('google_play', 'app_store')),
  product_id text not null,
  purchase_token text not null unique,
  last_verified_at timestamptz not null default now(),
  last_store_state text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.plus_purchase_credentials enable row level security;
revoke all on public.plus_purchase_credentials from anon, authenticated;
