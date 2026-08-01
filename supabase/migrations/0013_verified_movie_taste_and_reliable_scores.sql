-- Verified TMDB movie taste and privacy-safe similarity reads.

alter table public.taste_items drop constraint if exists taste_items_type_check;
alter table public.taste_items add constraint taste_items_type_check check (
  item_type in (
    'artist', 'track', 'genre', 'movie', 'director', 'movie_genre',
    'keyword', 'game', 'game_genre'
  )
);

create or replace function public.replace_verified_movie_taste_items(
  target_user_id uuid,
  payload jsonb
)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare affected integer;
begin
  if jsonb_typeof(payload) <> 'array' or jsonb_array_length(payload) > 300 then
    raise exception 'invalid_movie_taste_payload';
  end if;
  if exists (
    select 1 from jsonb_array_elements(payload) item
    where item ->> 'provider' <> 'movies'
       or item ->> 'item_type' not in ('movie', 'director', 'movie_genre', 'keyword')
       or nullif(btrim(item ->> 'external_item_id'), '') is null
       or coalesce((item ->> 'weight')::numeric, 0) <= 0
       or coalesce(item -> 'metadata' ->> 'source', '') <> 'tmdb'
  ) then raise exception 'unverified_movie_taste_item'; end if;

  delete from public.taste_items where user_id = target_user_id and provider = 'movies';
  insert into public.taste_items (
    user_id, provider, item_type, external_item_id, weight, metadata, source_updated_at
  )
  select target_user_id, 'movies', item ->> 'item_type', item ->> 'external_item_id',
    least((item ->> 'weight')::numeric, 1000), item -> 'metadata', now()
  from jsonb_array_elements(payload) item;
  get diagnostics affected = row_count;
  return affected;
end;
$$;

revoke all on function public.replace_verified_movie_taste_items(uuid, jsonb) from public;
grant execute on function public.replace_verified_movie_taste_items(uuid, jsonb) to service_role;

create or replace function public.replace_manual_taste_items(
  target_user_id uuid,
  payload jsonb
)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare affected integer;
begin
  if jsonb_typeof(payload) <> 'array' or jsonb_array_length(payload) > 60 then
    raise exception 'invalid_manual_taste_payload';
  end if;
  if exists (
    select 1 from jsonb_array_elements(payload) item
    where item ->> 'provider' not in ('spotify', 'movies', 'steam')
       or item ->> 'item_type' not in ('artist', 'movie', 'game')
       or coalesce(item -> 'metadata' ->> 'source', '') <> 'manual'
       or nullif(btrim(item ->> 'external_item_id'), '') is null
       or coalesce((item ->> 'weight')::numeric, 0) <= 0
  ) then raise exception 'invalid_manual_taste_item'; end if;

  delete from public.taste_items
  where user_id = target_user_id and metadata ->> 'source' = 'manual';
  insert into public.taste_items (
    user_id, provider, item_type, external_item_id, weight, metadata, source_updated_at
  )
  select target_user_id, item ->> 'provider', item ->> 'item_type',
    item ->> 'external_item_id', least((item ->> 'weight')::numeric, 1000),
    item -> 'metadata', now()
  from jsonb_array_elements(payload) item;
  get diagnostics affected = row_count;
  return affected;
end;
$$;

revoke all on function public.replace_manual_taste_items(uuid, jsonb) from public;
grant execute on function public.replace_manual_taste_items(uuid, jsonb) to service_role;

-- Raw similarity rows can reveal a relationship between two users and can
-- expose misleading percentages on sparse data. Clients must use the guarded RPC.
drop policy if exists taste_similarity_participants_read on public.taste_similarity;

create or replace function public.get_my_taste_similarity(target_user_id uuid)
returns table (
  music_score numeric,
  movie_score numeric,
  game_score numeric,
  overall_score numeric,
  confidence numeric,
  common_music_count integer,
  common_movie_count integer,
  common_game_count integer,
  calculated_at timestamptz
)
language sql
stable
security definer
set search_path = public
as $$
  select
    case when similarity.confidence >= 35 then similarity.music_score end,
    case when similarity.confidence >= 35 then similarity.movie_score end,
    case when similarity.confidence >= 35 then similarity.game_score end,
    case when similarity.confidence >= 35 then
      public.taste_score_for_user(auth.uid(), target_user_id)
    end,
    similarity.confidence,
    similarity.common_music_count,
    similarity.common_movie_count,
    similarity.common_game_count,
    similarity.calculated_at
  from public.taste_similarity similarity
  where auth.uid() is not null
    and target_user_id <> auth.uid()
    and similarity.user_a_id = least(auth.uid(), target_user_id)
    and similarity.user_b_id = greatest(auth.uid(), target_user_id)
    and not exists (
      select 1 from public.user_blocks block
      where (block.blocker_id = auth.uid() and block.blocked_id = target_user_id)
         or (block.blocker_id = target_user_id and block.blocked_id = auth.uid())
    );
$$;

revoke all on function public.get_my_taste_similarity(uuid) from public;
grant execute on function public.get_my_taste_similarity(uuid) to authenticated;

create or replace function public.taste_score_for_user(
  target_owner_id uuid,
  target_other_id uuid
)
returns numeric
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  settings public.taste_matching_preferences%rowtype;
  similarity public.taste_similarity%rowtype;
  weighted_total numeric := 0;
  available_weight numeric := 0;
begin
  select * into settings from public.taste_matching_preferences
  where user_id = target_owner_id;
  select * into similarity from public.taste_similarity
  where user_a_id = least(target_owner_id, target_other_id)
    and user_b_id = greatest(target_owner_id, target_other_id);
  if similarity.user_a_id is null or similarity.confidence < 35 then return null; end if;
  if coalesce(settings.spotify_enabled, true)
      and similarity.music_score is not null
      and (
        not exists (select 1 from public.external_accounts where user_id = target_owner_id and provider = 'spotify')
        or exists (select 1 from public.external_accounts where user_id = target_owner_id and provider = 'spotify' and matching_enabled)
      ) then
    weighted_total := weighted_total + similarity.music_score * 45;
    available_weight := available_weight + 45;
  end if;
  if coalesce(settings.movies_enabled, true)
      and similarity.movie_score is not null
      and (
        not exists (select 1 from public.external_accounts where user_id = target_owner_id and provider = 'letterboxd')
        or exists (select 1 from public.external_accounts where user_id = target_owner_id and provider = 'letterboxd' and matching_enabled)
      ) then
    weighted_total := weighted_total + similarity.movie_score * 35;
    available_weight := available_weight + 35;
  end if;
  if coalesce(settings.games_enabled, true)
      and similarity.game_score is not null
      and (
        not exists (select 1 from public.external_accounts where user_id = target_owner_id and provider = 'steam')
        or exists (select 1 from public.external_accounts where user_id = target_owner_id and provider = 'steam' and matching_enabled)
      ) then
    weighted_total := weighted_total + similarity.game_score * 20;
    available_weight := available_weight + 20;
  end if;
  if available_weight = 0 then return null; end if;
  return round(weighted_total / available_weight, 2);
end;
$$;

revoke all on function public.taste_score_for_user(uuid, uuid) from public;
