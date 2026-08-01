-- ORTAM 0.17 canonical social identity, taste matching, mutual approval and calls.
-- Apply after 0010_live_social_backend.sql.

alter table public.profiles add column if not exists gender text;
alter table public.discovery_preferences
  add column if not exists preferred_genders text[] not null default '{}';

create table if not exists public.profile_links (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  provider text not null,
  url text not null,
  custom_label text,
  position smallint not null default 0,
  is_visible boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint profile_links_provider_check check (
    provider in ('spotify', 'letterboxd', 'steam', 'instagram', 'x', 'website')
  ),
  constraint profile_links_url_check check (
    url ~* '^https?://[^[:space:]]+$'
  ),
  constraint profile_links_one_provider_per_user unique (user_id, provider)
);

create index if not exists profile_links_public_index
  on public.profile_links (user_id, position)
  where is_visible;

alter table public.profile_links enable row level security;

drop policy if exists profile_links_read on public.profile_links;
create policy profile_links_read
on public.profile_links for select to authenticated
using (is_visible or user_id = auth.uid());

drop policy if exists profile_links_manage_own on public.profile_links;
-- Writes are RPC-only so replacing multiple cards is atomic.

create or replace function public.replace_my_profile_links(payload jsonb)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  item jsonb;
  link_id uuid;
  link_provider text;
  link_url text;
  link_label text;
  link_position smallint;
  link_visible boolean;
  seen_providers text[] := '{}';
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  if jsonb_typeof(payload) <> 'array' then raise exception 'invalid_profile_links'; end if;
  if jsonb_array_length(payload) > 6 then raise exception 'too_many_profile_links'; end if;

  for item in select value from jsonb_array_elements(payload)
  loop
    link_id := coalesce(nullif(item ->> 'id', '')::uuid, gen_random_uuid());
    link_provider := nullif(btrim(item ->> 'provider'), '');
    link_url := nullif(btrim(item ->> 'url'), '');
    link_label := nullif(btrim(item ->> 'custom_label'), '');
    link_position := coalesce((item ->> 'position')::smallint, 0);
    link_visible := coalesce((item ->> 'is_visible')::boolean, true);

    if link_provider not in ('spotify', 'letterboxd', 'steam', 'instagram', 'x', 'website')
        or link_url is null or link_url !~* '^https?://[^[:space:]]+$' then
      raise exception 'invalid_profile_link';
    end if;
    if link_provider = any(seen_providers) then raise exception 'duplicate_profile_provider'; end if;
    seen_providers := array_append(seen_providers, link_provider);
    if link_label is not null and char_length(link_label) > 32 then
      raise exception 'profile_link_label_too_long';
    end if;

    if link_provider = 'spotify' and link_url !~* '^https://([a-z0-9-]+\.)?open\.spotify\.com(/|$)' then
      raise exception 'invalid_spotify_url';
    elsif link_provider = 'letterboxd' and link_url !~* '^https://([a-z0-9-]+\.)?letterboxd\.com(/|$)' then
      raise exception 'invalid_letterboxd_url';
    elsif link_provider = 'steam' and link_url !~* '^https://([a-z0-9-]+\.)?(steamcommunity\.com|store\.steampowered\.com)(/|$)' then
      raise exception 'invalid_steam_url';
    elsif link_provider = 'instagram' and link_url !~* '^https://([a-z0-9-]+\.)?instagram\.com(/|$)' then
      raise exception 'invalid_instagram_url';
    elsif link_provider = 'x' and link_url !~* '^https://([a-z0-9-]+\.)?(x\.com|twitter\.com)(/|$)' then
      raise exception 'invalid_x_url';
    end if;
  end loop;

  delete from public.profile_links where user_id = auth.uid();

  insert into public.profile_links (
    id, user_id, provider, url, custom_label, position, is_visible, updated_at
  )
  select
    coalesce(nullif(value ->> 'id', '')::uuid, gen_random_uuid()),
    auth.uid(),
    value ->> 'provider',
    value ->> 'url',
    nullif(btrim(value ->> 'custom_label'), ''),
    coalesce((value ->> 'position')::smallint, 0),
    coalesce((value ->> 'is_visible')::boolean, true),
    now()
  from jsonb_array_elements(payload);
end;
$$;

revoke all on function public.replace_my_profile_links(jsonb) from public;
grant execute on function public.replace_my_profile_links(jsonb) to authenticated;

create table if not exists public.taste_matching_preferences (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  enabled boolean not null default false,
  spotify_enabled boolean not null default true,
  movies_enabled boolean not null default true,
  games_enabled boolean not null default true,
  minimum_score smallint not null default 60,
  updated_at timestamptz not null default now(),
  constraint taste_minimum_score_check check (minimum_score between 40 and 95),
  constraint taste_source_required check (
    not enabled or spotify_enabled or movies_enabled or games_enabled
  )
);

alter table public.taste_matching_preferences enable row level security;

drop policy if exists taste_preferences_own on public.taste_matching_preferences;
create policy taste_preferences_own
on public.taste_matching_preferences for all to authenticated
using (user_id = auth.uid())
with check (user_id = auth.uid());

create table if not exists public.taste_items (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  provider text not null,
  item_type text not null,
  external_item_id text not null,
  weight numeric(8,4) not null default 1,
  metadata jsonb not null default '{}'::jsonb,
  source_updated_at timestamptz,
  created_at timestamptz not null default now(),
  constraint taste_items_provider_check check (
    provider in ('spotify', 'movies', 'steam')
  ),
  constraint taste_items_type_check check (
    item_type in ('artist', 'track', 'genre', 'movie', 'director', 'keyword', 'game', 'game_genre')
  ),
  constraint taste_items_weight_check check (weight > 0 and weight <= 1000),
  constraint taste_items_unique unique (
    user_id, provider, item_type, external_item_id
  )
);

create index if not exists taste_items_lookup_index
  on public.taste_items (provider, item_type, external_item_id, user_id);

alter table public.taste_items enable row level security;

drop policy if exists taste_items_own_select on public.taste_items;
create policy taste_items_own_select
on public.taste_items for select to authenticated
using (user_id = auth.uid());

-- Writes are performed only by trusted synchronization functions/service role.

create or replace function public.replace_user_taste_items(
  target_user_id uuid,
  payload jsonb
)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  stored_count integer;
begin
  if target_user_id is null or not exists (
    select 1 from public.profiles where id = target_user_id
  ) then raise exception 'profile_not_found'; end if;
  if jsonb_typeof(payload) <> 'array' then raise exception 'invalid_taste_payload'; end if;
  if jsonb_array_length(payload) > 500 then raise exception 'too_many_taste_items'; end if;

  if exists (
    select 1
    from jsonb_array_elements(payload) item
    where item ->> 'provider' not in ('spotify', 'movies', 'steam')
      or item ->> 'item_type' not in (
        'artist', 'track', 'genre', 'movie', 'director', 'keyword',
        'game', 'game_genre'
      )
      or nullif(btrim(item ->> 'external_item_id'), '') is null
      or char_length(item ->> 'external_item_id') > 240
      or coalesce((item ->> 'weight')::numeric, 0) <= 0
      or coalesce((item ->> 'weight')::numeric, 0) > 1000
      or (item ->> 'provider' = 'spotify'
        and item ->> 'item_type' not in ('artist', 'track', 'genre'))
      or (item ->> 'provider' = 'movies'
        and item ->> 'item_type' not in ('movie', 'director', 'keyword'))
      or (item ->> 'provider' = 'steam'
        and item ->> 'item_type' not in ('game', 'game_genre'))
  ) then raise exception 'invalid_taste_item'; end if;

  delete from public.taste_items where user_id = target_user_id;

  insert into public.taste_items (
    user_id, provider, item_type, external_item_id, weight, metadata,
    source_updated_at
  )
  select
    target_user_id,
    item ->> 'provider',
    item ->> 'item_type',
    item ->> 'external_item_id',
    (item ->> 'weight')::numeric,
    coalesce(item -> 'metadata', '{}'::jsonb),
    coalesce((item ->> 'source_updated_at')::timestamptz, now())
  from jsonb_array_elements(payload) item;

  get diagnostics stored_count = row_count;
  return stored_count;
end;
$$;

revoke all on function public.replace_user_taste_items(uuid, jsonb) from public;
grant execute on function public.replace_user_taste_items(uuid, jsonb)
to service_role;

create table if not exists public.taste_similarity (
  user_a_id uuid not null references public.profiles(id) on delete cascade,
  user_b_id uuid not null references public.profiles(id) on delete cascade,
  music_score numeric(5,2),
  movie_score numeric(5,2),
  game_score numeric(5,2),
  overall_score numeric(5,2) not null,
  confidence numeric(5,2) not null default 0,
  common_music_count integer not null default 0,
  common_movie_count integer not null default 0,
  common_game_count integer not null default 0,
  calculated_at timestamptz not null default now(),
  primary key (user_a_id, user_b_id),
  constraint taste_similarity_order check (user_a_id < user_b_id),
  constraint taste_similarity_overall_check check (overall_score between 0 and 100),
  constraint taste_similarity_confidence_check check (confidence between 0 and 100)
);

create index if not exists taste_similarity_user_b_index
  on public.taste_similarity (user_b_id, overall_score desc);

alter table public.taste_similarity enable row level security;

drop policy if exists taste_similarity_participants_read on public.taste_similarity;
create policy taste_similarity_participants_read
on public.taste_similarity for select to authenticated
using (user_a_id = auth.uid() or user_b_id = auth.uid());

create table if not exists public.single_match_approvals (
  match_id uuid primary key references public.matches(id) on delete cascade,
  user_a_id uuid not null references public.profiles(id) on delete cascade,
  user_b_id uuid not null references public.profiles(id) on delete cascade,
  user_a_approved boolean not null default false,
  user_b_approved boolean not null default false,
  conversation_id uuid references public.conversations(id) on delete set null,
  expires_at timestamptz not null default (now() + interval '2 minutes'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint single_approval_distinct_users check (user_a_id <> user_b_id),
  constraint single_approval_order check (user_a_id < user_b_id)
);

alter table public.single_match_approvals enable row level security;

drop policy if exists single_match_approvals_participant_read on public.single_match_approvals;
create policy single_match_approvals_participant_read
on public.single_match_approvals for select to authenticated
using (user_a_id = auth.uid() or user_b_id = auth.uid());

create table if not exists public.single_search_queue (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  purpose text not null,
  min_age smallint not null,
  max_age smallint not null,
  max_distance_km smallint not null,
  verified_only boolean not null default true,
  preferred_neighborhood_id uuid references public.neighborhoods(id) on delete set null,
  status text not null default 'waiting',
  match_id uuid references public.matches(id) on delete set null,
  candidate_id uuid references public.profiles(id) on delete set null,
  candidate_name text,
  expires_at timestamptz not null default (now() + interval '2 minutes'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint single_search_queue_status_check check (
    status in ('waiting', 'matched', 'ready', 'cancelled')
  ),
  constraint single_search_queue_age_check check (
    min_age >= 18 and max_age >= min_age and max_age <= 99
  ),
  constraint single_search_queue_distance_check check (
    max_distance_km between 1 and 100
  )
);

create index if not exists single_search_waiting_index
  on public.single_search_queue (status, purpose, created_at)
  where status = 'waiting';

alter table public.single_search_queue enable row level security;

drop policy if exists single_search_queue_own_read on public.single_search_queue;
create policy single_search_queue_own_read
on public.single_search_queue for select to authenticated
using (user_id = auth.uid());

-- Queue writes are intentionally RPC-only so one user cannot approve or pair
-- another user by writing directly from the client.

create or replace function public.has_active_plus(target_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.plus_entitlements entitlement
    where entitlement.user_id = target_user_id
      and entitlement.status = 'active'
      and (entitlement.expires_at is null or entitlement.expires_at > now())
  );
$$;

revoke all on function public.has_active_plus(uuid) from public;
-- Internal helper: security-definer matching RPCs may call it; clients may not.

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
  select * into settings
  from public.taste_matching_preferences
  where user_id = target_owner_id;

  select * into similarity
  from public.taste_similarity
  where user_a_id = least(target_owner_id, target_other_id)
    and user_b_id = greatest(target_owner_id, target_other_id);

  if similarity.user_a_id is null then return null; end if;

  if coalesce(settings.spotify_enabled, true)
      and similarity.music_score is not null then
    weighted_total := weighted_total + similarity.music_score * 45;
    available_weight := available_weight + 45;
  end if;
  if coalesce(settings.movies_enabled, true)
      and similarity.movie_score is not null then
    weighted_total := weighted_total + similarity.movie_score * 35;
    available_weight := available_weight + 35;
  end if;
  if coalesce(settings.games_enabled, true)
      and similarity.game_score is not null then
    weighted_total := weighted_total + similarity.game_score * 20;
    available_weight := available_weight + 20;
  end if;

  if available_weight = 0 then return null; end if;
  return round(weighted_total / available_weight, 2);
end;
$$;

revoke all on function public.taste_score_for_user(uuid, uuid) from public;
-- Internal helper: prevents clients from probing two unrelated users' score.

-- Replaced with a PostGIS implementation by migration 0017. Keeping the
-- compatibility helper here lets earlier schemas compile in order.
create or replace function public.within_discovery_distance(
  viewer_id uuid, candidate_id uuid, maximum_km integer
) returns boolean language sql stable security definer set search_path = public as $$
  select true;
$$;
revoke all on function public.within_discovery_distance(uuid,uuid,integer) from public;

create or replace function public.start_single_search(
  target_purpose text,
  target_min_age smallint,
  target_max_age smallint,
  target_max_distance_km smallint,
  target_verified_only boolean,
  target_neighborhood_id uuid default null
)
returns table (
  search_status text,
  match_id uuid,
  participant_id uuid,
  participant_name text
)
language plpgsql
security definer
set search_path = public
as $$
declare
  current_profile public.profiles%rowtype;
  candidate_profile public.profiles%rowtype;
  candidate_queue public.single_search_queue%rowtype;
  current_taste public.taste_matching_preferences%rowtype;
  current_taste_required boolean := false;
  target_match_id uuid;
  normalized_purpose text;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  normalized_purpose := nullif(btrim(target_purpose), '');
  if normalized_purpose is null then raise exception 'purpose_required'; end if;
  if target_min_age < 18 or target_max_age < target_min_age or target_max_age > 99 then
    raise exception 'invalid_age_range';
  end if;
  if target_max_distance_km < 1 or target_max_distance_km > 100 then
    raise exception 'invalid_distance';
  end if;
  perform pg_advisory_xact_lock(hashtext('ortam_single_match_queue'));

  select * into current_profile from public.profiles where id = auth.uid();
  if current_profile.id is null or current_profile.is_suspended then
    raise exception 'profile_not_eligible';
  end if;

  -- Expired queue rows cannot participate in a new pairing. Cancel the
  -- pending match first so neither participant can keep a stale approval.
  update public.matches match_row
  set status = 'cancelled'
  where match_row.status = 'pending'
    and match_row.id in (
      select distinct queue.match_id
      from public.single_search_queue queue
      where queue.status = 'matched'
        and queue.expires_at <= now()
        and queue.match_id is not null
    );

  update public.single_search_queue queue
  set status = 'cancelled', match_id = null, candidate_id = null,
      candidate_name = null, updated_at = now()
  where queue.status in ('waiting', 'matched') and queue.expires_at <= now();

  -- Preserve an already matched/ready session on duplicate taps.
  if exists (
    select 1 from public.single_search_queue queue
    where queue.user_id = auth.uid()
      and queue.status in ('matched', 'ready')
      and queue.expires_at > now()
  ) then
    return query
    select queue.status, queue.match_id, queue.candidate_id, queue.candidate_name
    from public.single_search_queue queue
    where queue.user_id = auth.uid();
    return;
  end if;

  insert into public.single_search_queue (
    user_id, purpose, min_age, max_age, max_distance_km, verified_only,
    preferred_neighborhood_id, status, match_id, candidate_id,
    candidate_name, expires_at, updated_at
  ) values (
    auth.uid(), normalized_purpose, target_min_age, target_max_age,
    target_max_distance_km, target_verified_only, target_neighborhood_id,
    'waiting', null, null, null, now() + interval '2 minutes', now()
  )
  on conflict (user_id) do update
  set purpose = excluded.purpose,
      min_age = excluded.min_age,
      max_age = excluded.max_age,
      max_distance_km = excluded.max_distance_km,
      verified_only = excluded.verified_only,
      preferred_neighborhood_id = excluded.preferred_neighborhood_id,
      status = 'waiting', match_id = null, candidate_id = null,
      candidate_name = null, expires_at = excluded.expires_at,
      updated_at = now();

  select * into current_taste
  from public.taste_matching_preferences
  where user_id = auth.uid();
  current_taste_required := public.has_active_plus(auth.uid())
    and coalesce(current_taste.enabled, false);

  select queue.* into candidate_queue
  from public.single_search_queue queue
  join public.profiles profile on profile.id = queue.user_id
  left join public.taste_matching_preferences candidate_settings
    on candidate_settings.user_id = queue.user_id
  left join public.taste_similarity similarity
    on similarity.user_a_id = least(auth.uid(), queue.user_id)
   and similarity.user_b_id = greatest(auth.uid(), queue.user_id)
  where queue.user_id <> auth.uid()
    and queue.status = 'waiting'
    and queue.expires_at > now()
    and queue.purpose = normalized_purpose
    and not profile.is_suspended
    and coalesce((select privacy.allow_discovery from public.privacy_settings privacy where privacy.user_id = queue.user_id), true)
    and coalesce((select privacy.allow_discovery from public.privacy_settings privacy where privacy.user_id = auth.uid()), true)
    and public.within_discovery_distance(
      auth.uid(), queue.user_id,
      least(target_max_distance_km::integer, queue.max_distance_km::integer)
    )
    and (
      coalesce(cardinality((select preferred_genders from public.discovery_preferences where user_id = auth.uid())), 0) = 0
      or profile.gender = any(coalesce((select preferred_genders from public.discovery_preferences where user_id = auth.uid()), '{}'::text[]))
    )
    and (
      coalesce(cardinality((select preferred_genders from public.discovery_preferences where user_id = queue.user_id)), 0) = 0
      or current_profile.gender = any(coalesce((select preferred_genders from public.discovery_preferences where user_id = queue.user_id), '{}'::text[]))
    )
    and profile.age between target_min_age and target_max_age
    and current_profile.age between queue.min_age and queue.max_age
    and (not target_verified_only or profile.verification_status = 'verified')
    and (not queue.verified_only or current_profile.verification_status = 'verified')
    and (
      target_neighborhood_id is null
      or queue.preferred_neighborhood_id is null
      or target_neighborhood_id = queue.preferred_neighborhood_id
    )
    and not exists (
      select 1 from public.user_blocks block
      where (block.blocker_id = auth.uid() and block.blocked_id = queue.user_id)
         or (block.blocker_id = queue.user_id and block.blocked_id = auth.uid())
    )
    and (
      not current_taste_required
      or (
        public.taste_score_for_user(auth.uid(), queue.user_id)
          >= current_taste.minimum_score
        and similarity.confidence >= 35
      )
    )
    and (
      not (
        public.has_active_plus(queue.user_id)
        and coalesce(candidate_settings.enabled, false)
      )
      or (
        public.taste_score_for_user(queue.user_id, auth.uid())
          >= candidate_settings.minimum_score
        and similarity.confidence >= 35
      )
    )
  order by
    case when current_taste_required
      then public.taste_score_for_user(auth.uid(), queue.user_id) end
      desc nulls last,
    cardinality(array(
      select unnest(current_profile.interests)
      intersect
      select unnest(profile.interests)
    )) desc,
    queue.created_at
  for update of queue skip locked
  limit 1;

  if candidate_queue.user_id is null then
    return query select 'waiting'::text, null::uuid, null::uuid, null::text;
    return;
  end if;

  select * into candidate_profile
  from public.profiles where id = candidate_queue.user_id;
  insert into public.matches (mode, status, district, expires_at)
  values (
    'single',
    'pending',
    coalesce(
      (select neighborhood.district from public.neighborhoods neighborhood
       where neighborhood.id = target_neighborhood_id),
      current_profile.district,
      candidate_profile.district
    ),
    now() + interval '2 minutes'
  ) returning id into target_match_id;

  insert into public.match_members (match_id, user_id)
  values (target_match_id, auth.uid()),
         (target_match_id, candidate_queue.user_id);

  insert into public.single_match_approvals (
    match_id, user_a_id, user_b_id, expires_at
  ) values (
    target_match_id,
    least(auth.uid(), candidate_queue.user_id),
    greatest(auth.uid(), candidate_queue.user_id),
    now() + interval '2 minutes'
  );

  update public.single_search_queue
  set status = 'matched', match_id = target_match_id,
      candidate_id = candidate_queue.user_id,
      candidate_name = coalesce(nullif(candidate_profile.display_name, ''), 'ORTAM kullanıcısı'),
      expires_at = now() + interval '2 minutes', updated_at = now()
  where user_id = auth.uid();

  update public.single_search_queue
  set status = 'matched', match_id = target_match_id,
      candidate_id = auth.uid(),
      candidate_name = coalesce(nullif(current_profile.display_name, ''), 'ORTAM kullanıcısı'),
      expires_at = now() + interval '2 minutes', updated_at = now()
  where user_id = candidate_queue.user_id;

  return query select 'matched'::text, target_match_id,
    candidate_queue.user_id,
    coalesce(nullif(candidate_profile.display_name, ''), 'ORTAM kullanıcısı');
end;
$$;

grant execute on function public.start_single_search(
  text, smallint, smallint, smallint, boolean, uuid
) to authenticated;

create or replace function public.get_single_search_state()
returns table (
  search_status text,
  match_id uuid,
  participant_id uuid,
  participant_name text
)
language sql
stable
security definer
set search_path = public
as $$
  select queue.status, queue.match_id, queue.candidate_id, queue.candidate_name
  from public.single_search_queue queue
  where queue.user_id = auth.uid();
$$;

grant execute on function public.get_single_search_state()
to authenticated;

create or replace function public.approve_single_match(target_match_id uuid)
returns table (
  current_user_approved boolean,
  peer_approved boolean,
  conversation_id uuid
)
language plpgsql
security definer
set search_path = public
as $$
declare
  approval public.single_match_approvals%rowtype;
  target_conversation_id uuid;
  pair_key text;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;

  select * into approval
  from public.single_match_approvals
  where match_id = target_match_id
  for update;

  if approval.match_id is null then raise exception 'match_not_found'; end if;
  if auth.uid() <> approval.user_a_id and auth.uid() <> approval.user_b_id then
    raise exception 'not_match_member';
  end if;
  if approval.expires_at <= now() then
    update public.matches set status = 'cancelled'
    where id = target_match_id and status = 'pending';
    update public.single_search_queue
    set status = 'cancelled', match_id = null, candidate_id = null,
        candidate_name = null, updated_at = now()
    where match_id = target_match_id;
    return query select false, false, null::uuid;
    return;
  end if;

  update public.single_match_approvals
  set
    user_a_approved = case
      when auth.uid() = user_a_id then true else user_a_approved end,
    user_b_approved = case
      when auth.uid() = user_b_id then true else user_b_approved end,
    updated_at = now()
  where match_id = target_match_id
  returning * into approval;

  if approval.user_a_approved and approval.user_b_approved then
    pair_key := 'single-match:' || target_match_id::text;
    insert into public.conversations (match_id, type, title, conversation_key)
    values (target_match_id, 'single', 'Tekli eşleşme', pair_key)
    on conflict (conversation_key) do update set match_id = excluded.match_id
    returning id into target_conversation_id;

    insert into public.conversation_members (
      conversation_id, user_id, left_at, hidden_at, archived_at, presence_visible
    ) values
      (target_conversation_id, approval.user_a_id, null, null, null, true),
      (target_conversation_id, approval.user_b_id, null, null, null, true)
    on conflict (conversation_id, user_id) do update
    set left_at = null, hidden_at = null, presence_visible = true,
        rejoined_at = now();

    update public.single_match_approvals
    set conversation_id = target_conversation_id, updated_at = now()
    where match_id = target_match_id;

    update public.matches set status = 'active'
    where id = target_match_id;

    update public.single_search_queue
    set status = 'ready', updated_at = now()
    where match_id = target_match_id;
  else
    target_conversation_id := approval.conversation_id;
  end if;

  return query
  select
    case when auth.uid() = approval.user_a_id
      then approval.user_a_approved else approval.user_b_approved end,
    case when auth.uid() = approval.user_a_id
      then approval.user_b_approved else approval.user_a_approved end,
    target_conversation_id;
end;
$$;

grant execute on function public.approve_single_match(uuid)
to authenticated;

create or replace function public.open_approved_single_conversation(
  target_match_id uuid
)
returns table (
  conversation_id uuid,
  participant_id uuid,
  participant_name text
)
language plpgsql
security definer
set search_path = public
as $$
declare
  approval public.single_match_approvals%rowtype;
  other_user_id uuid;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;

  select * into approval
  from public.single_match_approvals
  where match_id = target_match_id;

  if approval.match_id is null then raise exception 'match_not_found'; end if;
  if auth.uid() <> approval.user_a_id and auth.uid() <> approval.user_b_id then
    raise exception 'not_match_member';
  end if;
  if not approval.user_a_approved or not approval.user_b_approved
      or approval.conversation_id is null then
    raise exception 'mutual_approval_required';
  end if;

  other_user_id := case when auth.uid() = approval.user_a_id
    then approval.user_b_id else approval.user_a_id end;

  return query
  select approval.conversation_id, profile.id,
    coalesce(nullif(profile.display_name, ''), 'ORTAM kullanıcısı')
  from public.profiles profile
  where profile.id = other_user_id;
end;
$$;

grant execute on function public.open_approved_single_conversation(uuid)
to authenticated;

create or replace function public.cancel_single_search()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  queue public.single_search_queue%rowtype;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;

  select * into queue from public.single_search_queue
  where user_id = auth.uid() for update;

  if queue.match_id is not null then
    update public.matches set status = 'cancelled'
    where id = queue.match_id and status = 'pending';

    update public.single_search_queue peer
    set status = 'waiting', match_id = null, candidate_id = null,
        candidate_name = null, expires_at = now() + interval '2 minutes',
        updated_at = now()
    where peer.match_id = queue.match_id and peer.user_id <> auth.uid()
      and peer.status = 'matched';
  end if;

  update public.single_search_queue
  set status = 'cancelled', match_id = null, candidate_id = null,
      candidate_name = null, updated_at = now()
  where user_id = auth.uid();
end;
$$;

grant execute on function public.cancel_single_search()
to authenticated;

-- Kept for clients that still hold a concrete match id. It now also restores
-- the other participant to the waiting queue instead of leaving stale ticks.
create or replace function public.cancel_single_match(target_match_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  if not exists (
    select 1 from public.match_members member
    where member.match_id = target_match_id and member.user_id = auth.uid()
  ) then raise exception 'not_match_member'; end if;

  update public.matches set status = 'cancelled'
  where id = target_match_id and status = 'pending';

  update public.single_search_queue
  set status = case when user_id = auth.uid() then 'cancelled' else 'waiting' end,
      match_id = null, candidate_id = null, candidate_name = null,
      expires_at = case when user_id = auth.uid() then expires_at
        else now() + interval '2 minutes' end,
      updated_at = now()
  where match_id = target_match_id;
end;
$$;

grant execute on function public.cancel_single_match(uuid)
to authenticated;

-- Prevent clients from bypassing mutual approval through the previous RPC.
revoke execute on function public.ensure_single_conversation(uuid)
from authenticated;

create table if not exists public.call_sessions (
  id uuid primary key,
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  caller_id uuid not null references public.profiles(id) on delete cascade,
  receiver_id uuid not null references public.profiles(id) on delete cascade,
  caller_name text not null default 'Kullanıcı',
  receiver_name text not null default 'Kullanıcı',
  call_type text not null,
  status text not null default 'creating',
  provider_session_id text,
  created_at timestamptz not null default now(),
  answered_at timestamptz,
  ended_at timestamptz,
  constraint call_type_check check (call_type in ('audio', 'video')),
  constraint call_status_check check (
    status in ('creating', 'ringing', 'connecting', 'connected', 'rejected',
      'missed', 'busy', 'cancelled', 'ended', 'failed')
  ),
  constraint call_distinct_users check (caller_id <> receiver_id)
);

alter table public.call_sessions
  add column if not exists caller_name text not null default 'Kullanıcı',
  add column if not exists receiver_name text not null default 'Kullanıcı';

create index if not exists call_sessions_receiver_index
  on public.call_sessions (receiver_id, created_at desc);
create index if not exists call_sessions_caller_index
  on public.call_sessions (caller_id, created_at desc);

alter table public.call_sessions enable row level security;

drop policy if exists call_sessions_participants_read on public.call_sessions;
create policy call_sessions_participants_read
on public.call_sessions for select to authenticated
using (caller_id = auth.uid() or receiver_id = auth.uid());

create or replace function public.update_call_status(
  target_call_id uuid,
  target_status text
)
returns public.call_sessions
language plpgsql
security definer
set search_path = public
as $$
declare
  target_call public.call_sessions%rowtype;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  if target_status not in (
    'ringing', 'connecting', 'connected', 'rejected', 'missed', 'busy',
    'cancelled', 'ended', 'failed'
  ) then raise exception 'invalid_call_status'; end if;

  select * into target_call
  from public.call_sessions
  where id = target_call_id
  for update;

  if target_call.id is null then raise exception 'call_not_found'; end if;
  if auth.uid() <> target_call.caller_id and auth.uid() <> target_call.receiver_id then
    raise exception 'not_call_participant';
  end if;
  if target_call.status in ('rejected', 'missed', 'busy', 'cancelled', 'ended', 'failed') then
    return target_call;
  end if;
  if target_status in ('connected', 'rejected', 'busy')
      and auth.uid() <> target_call.receiver_id then
    raise exception 'receiver_action_required';
  end if;
  if target_status = 'cancelled' and auth.uid() <> target_call.caller_id then
    raise exception 'caller_action_required';
  end if;

  update public.call_sessions
  set status = target_status,
      answered_at = case when target_status = 'connected'
        then coalesce(answered_at, now()) else answered_at end,
      ended_at = case when target_status in (
        'rejected', 'missed', 'busy', 'cancelled', 'ended', 'failed'
      ) then coalesce(ended_at, now()) else ended_at end
  where id = target_call_id
  returning * into target_call;

  return target_call;
end;
$$;

grant execute on function public.update_call_status(uuid, text)
to authenticated;

-- Provider identity is deliberately isolated from user-readable call records.
create table if not exists public.call_provider_assignments (
  call_id uuid primary key references public.call_sessions(id) on delete cascade,
  provider_key text not null,
  provider_room_id text,
  created_at timestamptz not null default now()
);

alter table public.call_provider_assignments enable row level security;
-- No authenticated policy: only service-role Edge Functions may read/write.

create table if not exists public.call_provider_health (
  provider_key text primary key,
  priority smallint not null,
  enabled boolean not null default true,
  healthy boolean not null default true,
  free_quota_available boolean not null default true,
  last_checked_at timestamptz,
  failure_count integer not null default 0,
  metadata jsonb not null default '{}'::jsonb
);

alter table public.call_provider_health enable row level security;
-- No authenticated policy: provider routing remains server-side.

alter table public.profile_links replica identity full;
alter table public.taste_matching_preferences replica identity full;
alter table public.single_match_approvals replica identity full;
alter table public.single_search_queue replica identity full;
alter table public.call_sessions replica identity full;

-- Realtime publication is idempotent only through catalog checks.
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'single_match_approvals'
  ) then
    alter publication supabase_realtime add table public.single_match_approvals;
  end if;

  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'single_search_queue'
  ) then
    alter publication supabase_realtime add table public.single_search_queue;
  end if;

  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'call_sessions'
  ) then
    alter publication supabase_realtime add table public.call_sessions;
  end if;
end $$;

create or replace function public.calculate_taste_provider_score(
  target_user_a uuid,
  target_user_b uuid,
  target_provider text
)
returns numeric
language sql
stable
security definer
set search_path = public
as $$
  with union_items as (
    select
      coalesce(a.item_type, b.item_type) as item_type,
      coalesce(a.external_item_id, b.external_item_id) as external_item_id,
      coalesce(a.weight, 0)::numeric as weight_a,
      coalesce(b.weight, 0)::numeric as weight_b
    from (
      select item_type, external_item_id, max(weight) as weight
      from public.taste_items
      where user_id = target_user_a and provider = target_provider
      group by item_type, external_item_id
    ) a
    full outer join (
      select item_type, external_item_id, max(weight) as weight
      from public.taste_items
      where user_id = target_user_b and provider = target_provider
      group by item_type, external_item_id
    ) b using (item_type, external_item_id)
  )
  select case
    when coalesce(sum(greatest(weight_a, weight_b)), 0) = 0 then null
    else round(
      100 * sum(least(weight_a, weight_b))
        / sum(greatest(weight_a, weight_b)),
      2
    )
  end
  from union_items;
$$;

revoke all on function public.calculate_taste_provider_score(uuid, uuid, text)
from public;

create or replace function public.recalculate_my_taste_similarity()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  other_user_id uuid;
  user_a uuid;
  user_b uuid;
  music numeric;
  movies numeric;
  games numeric;
  total_weight numeric;
  total_score numeric;
  common_music integer;
  common_movies integer;
  common_games integer;
  confidence_score numeric;
  affected integer := 0;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;

  delete from public.taste_similarity
  where user_a_id = auth.uid() or user_b_id = auth.uid();

  for other_user_id in
    select distinct item.user_id
    from public.taste_items item
    where item.user_id <> auth.uid()
      and exists (
        select 1
        from public.taste_items mine
        where mine.user_id = auth.uid()
          and mine.provider = item.provider
          and mine.item_type = item.item_type
          and mine.external_item_id = item.external_item_id
      )
      and not exists (
        select 1 from public.user_blocks block
        where (block.blocker_id = auth.uid() and block.blocked_id = item.user_id)
           or (block.blocker_id = item.user_id and block.blocked_id = auth.uid())
      )
  loop
    music := public.calculate_taste_provider_score(
      auth.uid(), other_user_id, 'spotify'
    );
    movies := public.calculate_taste_provider_score(
      auth.uid(), other_user_id, 'movies'
    );
    games := public.calculate_taste_provider_score(
      auth.uid(), other_user_id, 'steam'
    );

    total_weight :=
      (case when music is null then 0 else 45 end)
      + (case when movies is null then 0 else 35 end)
      + (case when games is null then 0 else 20 end);
    if total_weight = 0 then continue; end if;

    total_score := round(
      (
        coalesce(music, 0) * 45
        + coalesce(movies, 0) * 35
        + coalesce(games, 0) * 20
      ) / total_weight,
      2
    );

    select count(*) into common_music
    from public.taste_items mine
    join public.taste_items theirs
      on theirs.user_id = other_user_id
     and theirs.provider = mine.provider
     and theirs.item_type = mine.item_type
     and theirs.external_item_id = mine.external_item_id
    where mine.user_id = auth.uid() and mine.provider = 'spotify';

    select count(*) into common_movies
    from public.taste_items mine
    join public.taste_items theirs
      on theirs.user_id = other_user_id
     and theirs.provider = mine.provider
     and theirs.item_type = mine.item_type
     and theirs.external_item_id = mine.external_item_id
    where mine.user_id = auth.uid() and mine.provider = 'movies';

    select count(*) into common_games
    from public.taste_items mine
    join public.taste_items theirs
      on theirs.user_id = other_user_id
     and theirs.provider = mine.provider
     and theirs.item_type = mine.item_type
     and theirs.external_item_id = mine.external_item_id
    where mine.user_id = auth.uid() and mine.provider = 'steam';

    confidence_score := least(
      100,
      (common_music * 4 + common_movies * 6 + common_games * 5)::numeric
    );

    user_a := least(auth.uid(), other_user_id);
    user_b := greatest(auth.uid(), other_user_id);

    insert into public.taste_similarity (
      user_a_id,
      user_b_id,
      music_score,
      movie_score,
      game_score,
      overall_score,
      confidence,
      common_music_count,
      common_movie_count,
      common_game_count,
      calculated_at
    )
    values (
      user_a,
      user_b,
      music,
      movies,
      games,
      total_score,
      confidence_score,
      common_music,
      common_movies,
      common_games,
      now()
    )
    on conflict (user_a_id, user_b_id) do update
    set music_score = excluded.music_score,
        movie_score = excluded.movie_score,
        game_score = excluded.game_score,
        overall_score = excluded.overall_score,
        confidence = excluded.confidence,
        common_music_count = excluded.common_music_count,
        common_movie_count = excluded.common_movie_count,
        common_game_count = excluded.common_game_count,
        calculated_at = now();

    affected := affected + 1;
  end loop;

  return affected;
end;
$$;

grant execute on function public.recalculate_my_taste_similarity()
to authenticated;
