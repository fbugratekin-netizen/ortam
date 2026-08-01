begin;

create extension if not exists postgis with schema extensions;

alter table public.profiles
  add column if not exists gender text;

alter table public.profiles drop constraint if exists profiles_gender_check;
alter table public.profiles add constraint profiles_gender_check
  check (gender is null or gender in ('woman', 'man', 'non_binary', 'unspecified'));
create table if not exists public.profile_locations (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  location extensions.geography(point, 4326) not null,
  accuracy_m integer not null check (accuracy_m between 0 and 50000),
  updated_at timestamptz not null default now()
);
alter table public.profile_locations enable row level security;
create policy "users read own precise location"
on public.profile_locations for select to authenticated using (user_id = auth.uid());

alter table public.discovery_preferences
  add column if not exists preferred_genders text[] not null default '{}';

alter table public.discovery_preferences drop constraint if exists preferred_genders_values_check;
alter table public.discovery_preferences add constraint preferred_genders_values_check
check (preferred_genders <@ array['woman','man','non_binary']::text[]);

alter table public.privacy_settings
  add column if not exists location_enabled boolean not null default false;

create table if not exists public.profile_photos (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  storage_path text not null,
  display_order smallint not null,
  moderation_status text not null default 'pending'
    check (moderation_status in ('pending', 'approved', 'rejected')),
  rejection_reason text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, display_order),
  unique (user_id, storage_path),
  check (display_order between 0 and 5)
);

create table if not exists public.verification_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  request_type text not null check (request_type in ('selfie', 'identity', 'university')),
  storage_paths text[] not null default '{}',
  status text not null default 'pending'
    check (status in ('pending', 'approved', 'rejected', 'cancelled')),
  reviewer_notes text,
  created_at timestamptz not null default now(),
  reviewed_at timestamptz
);

create unique index if not exists verification_one_active_type_idx
on public.verification_requests(user_id, request_type)
where status = 'pending';

insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
values ('verification-media', 'verification-media', false, 10485760,
  array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = false,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

create policy "users upload own verification media"
on storage.objects for insert to authenticated
with check (bucket_id = 'verification-media' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "users read own verification media"
on storage.objects for select to authenticated
using (bucket_id = 'verification-media' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "users delete own verification media"
on storage.objects for delete to authenticated
using (bucket_id = 'verification-media' and (storage.foldername(name))[1] = auth.uid()::text);

create table if not exists public.data_export_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'processing'
    check (status in ('processing', 'ready', 'failed', 'expired')),
  requested_at timestamptz not null default now(),
  completed_at timestamptz,
  expires_at timestamptz,
  error_code text
);

alter table public.profile_photos enable row level security;
alter table public.verification_requests enable row level security;
alter table public.data_export_requests enable row level security;

create policy "users manage own profile photos"
on public.profile_photos for all to authenticated
using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "approved profile photos are visible"
on public.profile_photos for select to authenticated
using (moderation_status = 'approved');
create policy "users create own verification requests"
on public.verification_requests for insert to authenticated
with check (user_id = auth.uid());
create policy "users read own verification requests"
on public.verification_requests for select to authenticated
using (user_id = auth.uid());
create policy "users read own export requests"
on public.data_export_requests for select to authenticated
using (user_id = auth.uid());

create or replace function public.normalize_privacy_settings()
returns trigger language plpgsql set search_path = public as $$
begin
  if new.anonymous_mode then
    new.show_distance := false;
    new.show_online := false;
  end if;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists privacy_settings_normalize on public.privacy_settings;
create trigger privacy_settings_normalize before insert or update
on public.privacy_settings for each row execute function public.normalize_privacy_settings();

create or replace function public.cancel_hidden_user_search()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if not new.allow_discovery then
    update public.matches m set status = 'cancelled'
    where m.status = 'pending' and exists (
      select 1 from public.match_members mm where mm.match_id = m.id and mm.user_id = new.user_id
    );
    update public.single_search_queue
      set status = 'cancelled', match_id = null, candidate_id = null,
          candidate_name = null, updated_at = now()
      where user_id = new.user_id and status in ('waiting', 'matched');
  end if;
  return new;
end;
$$;

drop trigger if exists privacy_settings_cancel_search on public.privacy_settings;
create trigger privacy_settings_cancel_search after insert or update of allow_discovery
on public.privacy_settings for each row execute function public.cancel_hidden_user_search();

create or replace function public.protect_single_queue_identity()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.candidate_id is not null and coalesce(
    (select anonymous_mode from public.privacy_settings where user_id = new.candidate_id), false
  ) then
    new.candidate_name := 'Anonim';
  end if;
  return new;
end;
$$;

drop trigger if exists single_queue_protect_identity on public.single_search_queue;
create trigger single_queue_protect_identity before insert or update
on public.single_search_queue for each row execute function public.protect_single_queue_identity();

create or replace function public.can_view_profile(target_user_id uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select target_user_id = auth.uid() or (
    exists (select 1 from public.profiles p where p.id = target_user_id and not p.is_suspended)
    and not coalesce((select s.anonymous_mode from public.privacy_settings s where s.user_id = target_user_id), false)
    and not exists (
      select 1 from public.user_blocks b where
        (b.blocker_id = auth.uid() and b.blocked_id = target_user_id) or
        (b.blocker_id = target_user_id and b.blocked_id = auth.uid())
    )
  );
$$;
revoke all on function public.can_view_profile(uuid) from public;
grant execute on function public.can_view_profile(uuid) to authenticated;

drop policy if exists "authenticated users can view profiles" on public.profiles;
create policy "users view privacy safe profiles"
on public.profiles for select to authenticated
using (public.can_view_profile(id));

drop policy if exists profile_links_read on public.profile_links;
create policy profile_links_privacy_safe_read
on public.profile_links for select to authenticated
using (user_id = auth.uid() or (is_visible and public.can_view_profile(user_id)));

drop policy if exists external_accounts_read on public.external_accounts;
create policy external_accounts_privacy_safe_read
on public.external_accounts for select to authenticated
using (user_id = auth.uid() or (profile_visible and public.can_view_profile(user_id)));

drop policy if exists "approved profile photos are visible" on public.profile_photos;
create policy "approved privacy safe profile photos are visible"
on public.profile_photos for select to authenticated
using (moderation_status = 'approved' and public.can_view_profile(user_id));

create or replace function public.get_my_privacy_settings()
returns public.privacy_settings language plpgsql stable security definer set search_path = public as $$
declare result public.privacy_settings%rowtype;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  select * into result from public.privacy_settings where user_id = auth.uid();
  if result.user_id is null then
    result.user_id := auth.uid(); result.allow_discovery := true;
    result.show_distance := true; result.show_online := true;
    result.anonymous_mode := false; result.updated_at := now();
  end if;
  return result;
end;
$$;

create or replace function public.update_my_privacy_settings(
  target_allow_discovery boolean, target_show_distance boolean,
  target_show_online boolean, target_anonymous_mode boolean,
  target_location_enabled boolean
) returns public.privacy_settings language plpgsql security definer set search_path = public as $$
declare result public.privacy_settings%rowtype;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  insert into public.privacy_settings(user_id, allow_discovery, show_distance, show_online, anonymous_mode, location_enabled)
  values (auth.uid(), target_allow_discovery, target_show_distance, target_show_online, target_anonymous_mode, target_location_enabled)
  on conflict (user_id) do update set
    allow_discovery = excluded.allow_discovery,
    show_distance = excluded.show_distance,
    show_online = excluded.show_online,
    anonymous_mode = excluded.anonymous_mode,
    location_enabled = excluded.location_enabled
  returning * into result;
  return result;
end;
$$;

create or replace function public.update_my_location(
  target_latitude double precision, target_longitude double precision,
  target_accuracy_m integer
) returns void language plpgsql security definer set search_path = public as $$
declare last_update timestamptz;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  if not coalesce((select location_enabled from public.privacy_settings where user_id = auth.uid()), false)
    then raise exception 'location_not_enabled'; end if;
  if target_latitude not between -90 and 90 or target_longitude not between -180 and 180
     or target_accuracy_m not between 0 and 50000 then raise exception 'invalid_location'; end if;
  select updated_at into last_update from public.profile_locations where user_id = auth.uid();
  if last_update is not null and last_update > now() - interval '30 seconds' then
    raise exception 'location_rate_limited';
  end if;
  insert into public.profile_locations(user_id, location, accuracy_m, updated_at)
  values (auth.uid(), extensions.st_setsrid(extensions.st_makepoint(target_longitude, target_latitude), 4326)::extensions.geography, target_accuracy_m, now())
  on conflict (user_id) do update set location = excluded.location,
    accuracy_m = excluded.accuracy_m, updated_at = now();
end;
$$;

create or replace function public.clear_my_location()
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  delete from public.profile_locations where user_id = auth.uid();
end;
$$;

create or replace function public.distance_km_to(target_user_id uuid)
returns numeric language sql stable security definer set search_path = public, extensions as $$
  select case
    when auth.uid() is null or target_user_id = auth.uid() then null
    when not coalesce((select show_distance and not anonymous_mode from public.privacy_settings where user_id = target_user_id), true) then null
    when viewer.location is null or target.location is null then null
    else round((st_distance(viewer.location, target.location) / 1000.0)::numeric, 1)
  end
  from public.profile_locations viewer, public.profile_locations target
  where viewer.user_id = auth.uid() and target.user_id = target_user_id
    and not exists (select 1 from public.user_blocks b where
      (b.blocker_id = auth.uid() and b.blocked_id = target_user_id) or
      (b.blocker_id = target_user_id and b.blocked_id = auth.uid()));
$$;

create or replace function public.within_discovery_distance(
  viewer_id uuid, candidate_id uuid, maximum_km integer
) returns boolean language sql stable security definer set search_path = public, extensions as $$
  select case
    when not coalesce((select location_enabled from public.privacy_settings where user_id = viewer_id), false)
      and not coalesce((select location_enabled from public.privacy_settings where user_id = candidate_id), false) then true
    when not coalesce((select location_enabled from public.privacy_settings where user_id = viewer_id), false)
      or not coalesce((select location_enabled from public.privacy_settings where user_id = candidate_id), false) then false
    else coalesce((
      select st_dwithin(viewer.location, candidate.location, maximum_km * 1000.0)
      from public.profile_locations viewer, public.profile_locations candidate
      where viewer.user_id = viewer_id and candidate.user_id = candidate_id
    ), false)
  end;
$$;
revoke all on function public.within_discovery_distance(uuid,uuid,integer) from public;

revoke all on function public.get_my_privacy_settings() from public;
revoke all on function public.update_my_privacy_settings(boolean,boolean,boolean,boolean,boolean) from public;
revoke all on function public.update_my_location(double precision,double precision,integer) from public;
revoke all on function public.distance_km_to(uuid) from public;
grant execute on function public.get_my_privacy_settings() to authenticated;
grant execute on function public.update_my_privacy_settings(boolean,boolean,boolean,boolean,boolean) to authenticated;
grant execute on function public.update_my_location(double precision,double precision,integer) to authenticated;
revoke all on function public.clear_my_location() from public;
grant execute on function public.clear_my_location() to authenticated;
grant execute on function public.distance_km_to(uuid) to authenticated;

create index if not exists profile_locations_location_gix on public.profile_locations using gist(location);
create index if not exists profile_photos_user_order_idx on public.profile_photos(user_id, display_order);
create index if not exists verification_requests_user_created_idx on public.verification_requests(user_id, created_at desc);

insert into public.profile_photos(user_id, storage_path, display_order, moderation_status)
select id, avatar_path, 0, 'approved'
from public.profiles
where avatar_path is not null and btrim(avatar_path) <> ''
on conflict (user_id, storage_path) do nothing;

create or replace function public.reorder_my_profile_photos(target_photo_ids uuid[])
returns void language plpgsql security definer set search_path = public as $$
declare owned_count integer; requested_count integer;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  requested_count := coalesce(array_length(target_photo_ids, 1), 0);
  if requested_count > 6 or requested_count <> (
    select count(distinct id) from unnest(target_photo_ids) id
  ) then raise exception 'invalid_photo_order'; end if;
  select count(*) into owned_count from public.profile_photos where user_id = auth.uid();
  if owned_count <> requested_count or exists (
    select 1 from unnest(target_photo_ids) requested(id)
    where not exists (select 1 from public.profile_photos p where p.id = requested.id and p.user_id = auth.uid())
  ) then raise exception 'photo_ownership_mismatch'; end if;
  update public.profile_photos set display_order = display_order + 20 where user_id = auth.uid();
  update public.profile_photos p set display_order = ordered.position - 1, updated_at = now()
  from unnest(target_photo_ids) with ordinality ordered(id, position)
  where p.id = ordered.id and p.user_id = auth.uid();
  update public.profiles profile set
    avatar_path = first_photo.storage_path,
    updated_at = now()
  from public.profile_photos first_photo
  where profile.id = auth.uid() and first_photo.user_id = profile.id and first_photo.display_order = 0;
end;
$$;

revoke all on function public.reorder_my_profile_photos(uuid[]) from public;
grant execute on function public.reorder_my_profile_photos(uuid[]) to authenticated;

create or replace function public.cancel_my_verification_request(target_request_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  update public.verification_requests set status = 'cancelled'
  where id = target_request_id and user_id = auth.uid() and status = 'pending';
  if not found then raise exception 'pending_request_not_found'; end if;
end;
$$;
revoke all on function public.cancel_my_verification_request(uuid) from public;
grant execute on function public.cancel_my_verification_request(uuid) to authenticated;

create or replace function public.get_my_discovery_preferences()
returns table(
  purpose text, minimum_age smallint, maximum_age smallint,
  maximum_distance_km smallint, verified_only boolean,
  neighborhood_slug text, gender text, preferred_genders text[]
) language sql stable security definer set search_path = public as $$
  select coalesce(d.purpose, 'Yeni arkadaş'), coalesce(d.min_age, 18::smallint),
    coalesce(d.max_age, 27::smallint), coalesce(d.max_distance_km, 8::smallint),
    coalesce(d.verified_only, true), coalesce(n.slug, 'konyaalti'),
    coalesce(p.gender, 'unspecified'), coalesce(d.preferred_genders, '{}'::text[])
  from public.profiles p
  left join public.discovery_preferences d on d.user_id = p.id
  left join public.neighborhoods n on n.id = d.preferred_neighborhood_id
  where p.id = auth.uid();
$$;

create or replace function public.update_my_discovery_preferences(
  target_purpose text, target_minimum_age smallint, target_maximum_age smallint,
  target_maximum_distance_km smallint, target_verified_only boolean,
  target_neighborhood_slug text, target_gender text, target_preferred_genders text[]
) returns void language plpgsql security definer set search_path = public as $$
declare target_neighborhood_id uuid;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  if nullif(btrim(target_purpose), '') is null then raise exception 'purpose_required'; end if;
  if target_minimum_age < 18 or target_maximum_age < target_minimum_age or target_maximum_age > 65 then raise exception 'invalid_age_range'; end if;
  if target_maximum_distance_km not between 1 and 50 then raise exception 'invalid_distance'; end if;
  if target_gender not in ('woman','man','non_binary','unspecified') then raise exception 'invalid_gender'; end if;
  if not (coalesce(target_preferred_genders, '{}'::text[]) <@ array['woman','man','non_binary']::text[]) then raise exception 'invalid_preferred_genders'; end if;
  select id into target_neighborhood_id from public.neighborhoods where slug = target_neighborhood_slug and is_active;
  if target_neighborhood_id is null then raise exception 'neighborhood_not_found'; end if;
  update public.profiles set gender = target_gender, updated_at = now() where id = auth.uid();
  insert into public.discovery_preferences(user_id, purpose, min_age, max_age, max_distance_km, verified_only, preferred_neighborhood_id, preferred_genders, updated_at)
  values(auth.uid(), btrim(target_purpose), target_minimum_age, target_maximum_age, target_maximum_distance_km, target_verified_only, target_neighborhood_id, coalesce(target_preferred_genders, '{}'::text[]), now())
  on conflict(user_id) do update set purpose = excluded.purpose, min_age = excluded.min_age,
    max_age = excluded.max_age, max_distance_km = excluded.max_distance_km,
    verified_only = excluded.verified_only, preferred_neighborhood_id = excluded.preferred_neighborhood_id,
    preferred_genders = excluded.preferred_genders, updated_at = now();
end;
$$;

revoke all on function public.get_my_discovery_preferences() from public;
revoke all on function public.update_my_discovery_preferences(text,smallint,smallint,smallint,boolean,text,text,text[]) from public;
grant execute on function public.get_my_discovery_preferences() to authenticated;
grant execute on function public.update_my_discovery_preferences(text,smallint,smallint,smallint,boolean,text,text,text[]) to authenticated;

create or replace function public.get_public_profile(target_user_id uuid)
returns table(
  id uuid, display_name text, age smallint, university_label text,
  district text, bio text, interests text[], verification_status text,
  avatar_url text, distance_km numeric, is_online boolean
) language sql stable security definer set search_path = public as $$
  select p.id, p.display_name, p.age, p.university_label, p.district,
    p.bio, p.interests, p.verification_status, p.avatar_url,
    public.distance_km_to(p.id),
    case
      when coalesce((select s.show_online and not s.anonymous_mode from public.privacy_settings s where s.user_id = p.id), true)
      then exists(select 1 from public.account_sessions session where session.user_id = p.id and session.revoked_at is null and session.last_seen_at > now() - interval '5 minutes')
      else null
    end
  from public.profiles p
  where p.id = target_user_id and public.can_view_profile(p.id);
$$;
revoke all on function public.get_public_profile(uuid) from public;
grant execute on function public.get_public_profile(uuid) to authenticated;

commit;
