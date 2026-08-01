begin;

-- Stable public keys used by the Flutter demo/live bridge.
alter table public.universities
  add column if not exists external_key text;
drop index if exists public.universities_external_key_unique;
create unique index universities_external_key_unique
  on public.universities (external_key);

alter table public.campus_groups
  add column if not exists external_key text;
drop index if exists public.campus_groups_external_key_unique;
create unique index campus_groups_external_key_unique
  on public.campus_groups (external_key);

alter table public.conversations
  add column if not exists conversation_key text;
drop index if exists public.conversations_conversation_key_unique;
create unique index conversations_conversation_key_unique
  on public.conversations (conversation_key);

insert into public.neighborhoods (city, district, name, slug, is_active)
values
  ('Antalya', 'Konyaaltı', 'Konyaaltı', 'konyaalti', true),
  ('Antalya', 'Muratpaşa', 'Kaleiçi', 'kaleici', true),
  ('Antalya', 'Kepez', 'Kepez', 'kepez', true),
  ('Antalya', 'Muratpaşa', 'Lara', 'lara', true)
on conflict (slug) do update set is_active = true;

insert into public.universities (name, city, email_domain, is_active, external_key)
values ('Akdeniz Üniversitesi', 'Antalya', 'akdeniz.edu.tr', true, 'akdeniz')
on conflict (external_key) do update
set name = excluded.name, city = excluded.city, is_active = true;

insert into public.campus_groups (university_id, group_type, name, external_key)
select university.id, seed.group_type, seed.name, seed.external_key
from public.universities university
cross join (
  values
    ('faculty', 'Tıp Fakültesi', 'akdeniz_tip'),
    ('faculty', 'Mühendislik Fakültesi', 'akdeniz_muhendislik'),
    ('community', 'Kampüs Kahve Topluluğu', 'akdeniz_kahve'),
    ('community', 'Oyun ve E-spor Topluluğu', 'akdeniz_oyun')
) as seed(group_type, name, external_key)
where university.external_key = 'akdeniz'
on conflict (external_key) do update
set name = excluded.name, group_type = excluded.group_type, is_active = true;

-- The Flutter client uses this RPC rather than querying fake seed profiles.
create or replace function public.search_profiles(
  search_query text,
  result_limit integer default 30
)
returns table (
  id uuid,
  display_name text,
  age smallint,
  university_label text,
  district text,
  bio text,
  interests text[],
  verification_status text
)
language sql
stable
security definer
set search_path = public
as $$
  select
    profile.id,
    profile.display_name,
    profile.age,
    profile.university_label,
    profile.district,
    profile.bio,
    profile.interests,
    profile.verification_status
  from public.profiles profile
  where profile.id <> auth.uid()
    and not profile.is_suspended
    and not exists (
      select 1 from public.user_blocks block
      where (block.blocker_id = auth.uid() and block.blocked_id = profile.id)
         or (block.blocker_id = profile.id and block.blocked_id = auth.uid())
    )
    and (
      profile.display_name ilike '%' || trim(search_query) || '%'
      or coalesce(profile.district, '') ilike '%' || trim(search_query) || '%'
    )
  order by profile.verification_status = 'verified' desc,
           profile.display_name asc
  limit greatest(1, least(result_limit, 50));
$$;

grant execute on function public.search_profiles(text, integer)
to authenticated;

create or replace function public.remove_friendship_with(target_user_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  delete from public.friendships
  where (user_id = auth.uid() and friend_id = target_user_id)
     or (user_id = target_user_id and friend_id = auth.uid());
end;
$$;

grant execute on function public.remove_friendship_with(uuid) to authenticated;

-- Only authoritative RPCs may create friendships, accept invite tokens or send
-- messages. This prevents direct REST writes from bypassing block/membership
-- checks implemented below.
drop policy if exists "users create own friendship edge" on public.friendships;
drop policy if exists "users delete own friendship edge" on public.friendships;
drop policy if exists "invite receiver accepts pending duo invite" on public.duo_invites;
drop policy if exists "invite receiver accepts friend invite" on public.friend_invites;
drop policy if exists "users send own friend requests" on public.friend_requests;
drop policy if exists "members send own messages" on public.messages;

-- The legacy RPC would create an instant friendship. Live clients must use the
-- request-based RPC below instead.
revoke execute on function public.accept_friend_invite(text) from authenticated;

-- Direct profile search also creates a request through an authoritative RPC.
create or replace function public.send_friend_request(target_user_id uuid)
returns public.friend_requests
language plpgsql
security definer
set search_path = public
as $$
declare
  existing_request public.friend_requests%rowtype;
  result_request public.friend_requests%rowtype;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  if target_user_id is null or target_user_id = auth.uid() then
    raise exception 'invalid_friend_target';
  end if;
  if not exists (
    select 1 from public.profiles
    where id = target_user_id and not is_suspended
  ) then raise exception 'friend_target_not_found'; end if;
  if exists (
    select 1 from public.user_blocks block
    where (block.blocker_id = auth.uid() and block.blocked_id = target_user_id)
       or (block.blocker_id = target_user_id and block.blocked_id = auth.uid())
  ) then raise exception 'friend_request_blocked'; end if;
  if exists (
    select 1 from public.friendships
    where user_id = auth.uid() and friend_id = target_user_id
  ) then raise exception 'already_friends'; end if;

  select * into existing_request
  from public.friend_requests request
  where request.status = 'pending'
    and (
      (request.sender_id = auth.uid() and request.receiver_id = target_user_id)
      or
      (request.sender_id = target_user_id and request.receiver_id = auth.uid())
    )
  limit 1;
  if existing_request.id is not null then return existing_request; end if;

  insert into public.friend_requests (sender_id, receiver_id, status)
  values (auth.uid(), target_user_id, 'pending')
  returning * into result_request;
  return result_request;
end;
$$;

grant execute on function public.send_friend_request(uuid) to authenticated;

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
  target public.friend_requests%rowtype;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;

  select * into target
  from public.friend_requests
  where id = target_request_id
  for update;

  if target.id is null then raise exception 'friend_request_not_found'; end if;
  if target.receiver_id <> auth.uid() then
    raise exception 'friend_request_access_denied';
  end if;
  if target.status <> 'pending' then
    raise exception 'friend_request_already_resolved';
  end if;
  if accept_request and exists (
    select 1 from public.user_blocks block
    where (block.blocker_id = target.sender_id and block.blocked_id = target.receiver_id)
       or (block.blocker_id = target.receiver_id and block.blocked_id = target.sender_id)
  ) then raise exception 'friend_request_blocked'; end if;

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

-- Opening a friend link creates a request. It never creates a friendship by
-- itself; the inviter must accept from notifications.
create or replace function public.request_friendship_from_invite(
  target_token text
)
returns public.friend_requests
language plpgsql
security definer
set search_path = public
as $$
declare
  target_invite public.friend_invites%rowtype;
  result_request public.friend_requests%rowtype;
begin
  if auth.uid() is null then
    raise exception 'authentication_required';
  end if;

  select * into target_invite
  from public.friend_invites
  where invite_token = upper(trim(target_token))
  for update;

  if not found then raise exception 'invite_not_found'; end if;
  if target_invite.status <> 'pending' then raise exception 'invite_not_pending'; end if;
  if target_invite.expires_at <= now() then
    update public.friend_invites set status = 'expired'
    where id = target_invite.id;
    raise exception 'invite_expired';
  end if;
  if target_invite.inviter_id = auth.uid() then
    raise exception 'cannot_request_self';
  end if;
  if exists (
    select 1 from public.user_blocks block
    where (block.blocker_id = auth.uid() and block.blocked_id = target_invite.inviter_id)
       or (block.blocker_id = target_invite.inviter_id and block.blocked_id = auth.uid())
  ) then
    raise exception 'friend_request_blocked';
  end if;

  select * into result_request
  from public.friend_requests request
  where request.status = 'pending'
    and (
      (request.sender_id = auth.uid() and request.receiver_id = target_invite.inviter_id)
      or
      (request.sender_id = target_invite.inviter_id and request.receiver_id = auth.uid())
    )
  limit 1;

  if result_request.id is null then
    insert into public.friend_requests (sender_id, receiver_id, status)
    values (auth.uid(), target_invite.inviter_id, 'pending')
    returning * into result_request;
  end if;

  update public.friend_invites
  set accepted_by = auth.uid(), accepted_at = now(), status = 'accepted'
  where id = target_invite.id;

  return result_request;
end;
$$;

grant execute on function public.request_friendship_from_invite(text)
to authenticated;

create or replace function public.ensure_single_conversation(
  candidate_user_id uuid default null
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
  candidate public.profiles%rowtype;
  pair_key text;
  target_conversation uuid;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;

  if candidate_user_id is not null then
    select * into candidate from public.profiles profile
    where profile.id = candidate_user_id
      and profile.id <> auth.uid()
      and not profile.is_suspended
      and not exists (
        select 1 from public.user_blocks block
        where (block.blocker_id = auth.uid() and block.blocked_id = profile.id)
           or (block.blocker_id = profile.id and block.blocked_id = auth.uid())
      );
  else
    select profile.* into candidate
    from public.profiles profile
    left join public.discovery_preferences preferences
      on preferences.user_id = auth.uid()
    where profile.id <> auth.uid()
      and not profile.is_suspended
      and (
        preferences.user_id is null
        or profile.age is null
        or profile.age between preferences.min_age and preferences.max_age
      )
      and (
        preferences.user_id is null
        or not preferences.verified_only
        or profile.verification_status = 'verified'
      )
      and not exists (
        select 1 from public.user_blocks block
        where (block.blocker_id = auth.uid() and block.blocked_id = profile.id)
           or (block.blocker_id = profile.id and block.blocked_id = auth.uid())
      )
    order by profile.verification_status = 'verified' desc, random()
    limit 1;
  end if;

  if candidate.id is null then raise exception 'candidate_not_found'; end if;

  pair_key := 'single:' || least(auth.uid()::text, candidate.id::text)
    || ':' || greatest(auth.uid()::text, candidate.id::text);

  insert into public.conversations (type, title, conversation_key)
  values ('single', coalesce(nullif(candidate.display_name, ''), 'Tekli eşleşme'), pair_key)
  on conflict (conversation_key) do update set title = excluded.title
  returning id into target_conversation;

  insert into public.conversation_members (conversation_id, user_id, left_at, hidden_at, archived_at, presence_visible)
  values
    (target_conversation, auth.uid(), null, null, null, true),
    (target_conversation, candidate.id, null, null, null, true)
  on conflict (conversation_id, user_id) do update
  set left_at = null, hidden_at = null, presence_visible = true, rejoined_at = now();

  return query select target_conversation, candidate.id,
    coalesce(nullif(candidate.display_name, ''), 'ORTAM kullanıcısı');
end;
$$;

grant execute on function public.ensure_single_conversation(uuid)
to authenticated;

create or replace function public.ensure_latest_duo_conversation()
returns table (conversation_id uuid, lobby_id uuid)
language plpgsql
security definer
set search_path = public
as $$
declare
  target_invite public.duo_invites%rowtype;
  target_conversation uuid;
  lobby_title text;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;

  select invite.* into target_invite
  from public.duo_invites invite
  where invite.status = 'accepted'
    and (invite.inviter_id = auth.uid() or invite.accepted_by = auth.uid())
  order by invite.accepted_at desc nulls last, invite.created_at desc
  limit 1;

  if target_invite.id is null then raise exception 'accepted_duo_invite_not_found'; end if;
  lobby_title := 'Duo eşleşmesi';

  insert into public.conversations (
    type, title, source_type, source_id, conversation_key
  )
  values (
    'duo', lobby_title, 'duo_lobby', target_invite.lobby_id,
    'duo:' || target_invite.lobby_id::text
  )
  on conflict (conversation_key) do update set title = excluded.title
  returning id into target_conversation;

  insert into public.conversation_members (
    conversation_id, user_id, left_at, hidden_at, archived_at, presence_visible
  )
  select target_conversation, member.user_id, null, null, null, true
  from public.duo_lobby_members member
  where member.lobby_id = target_invite.lobby_id
  on conflict (conversation_id, user_id) do update
  set left_at = null, hidden_at = null, presence_visible = true, rejoined_at = now();

  return query select target_conversation, target_invite.lobby_id;
end;
$$;

grant execute on function public.ensure_latest_duo_conversation()
to authenticated;

-- The legacy schema predates public/private plans. Tighten visibility and
-- membership writes before the live client starts using them.
create or replace function public.is_plan_participant(target_plan_id uuid)
returns boolean
language sql
stable
security definer set search_path = public
as $$
  select exists (
    select 1 from public.plan_members
    where plan_id = target_plan_id
      and user_id = auth.uid()
      and status in ('requested', 'approved', 'joined', 'accepted')
  ) or exists (
    select 1 from public.plans
    where id = target_plan_id and owner_id = auth.uid()
  );
$$;

drop policy if exists "authenticated users read active plans" on public.plans;
create policy "users read visible active plans"
on public.plans for select to authenticated
using (
  status in ('active', 'full')
  and (
    visibility = 'public'
    or owner_id = auth.uid()
    or exists (
      select 1 from public.plan_members member
      where member.plan_id = plans.id
        and member.user_id = auth.uid()
        and member.status = 'accepted'
    )
    or exists (
      select 1 from public.plan_join_requests request
      where request.plan_id = plans.id
        and request.requester_id = auth.uid()
        and request.status = 'pending'
    )
  )
);

drop policy if exists "users manage own plan membership" on public.plan_members;
drop policy if exists "users read own plan membership" on public.plan_members;
drop policy if exists "users join unshared public plans" on public.plan_members;
drop policy if exists "owners add own plan membership" on public.plan_members;
drop policy if exists "users leave own plan membership" on public.plan_members;
create policy "users read own plan membership"
on public.plan_members for select to authenticated
using (user_id = auth.uid());
create policy "owners add own plan membership"
on public.plan_members for insert to authenticated
with check (
  user_id = auth.uid()
  and status = 'accepted'
  and exists (
    select 1 from public.plans plan
    where plan.id = plan_members.plan_id
      and plan.owner_id = auth.uid()
  )
);

drop policy if exists "users request public shared plans" on public.plan_join_requests;
drop policy if exists "users request public shared unbanned plans" on public.plan_join_requests;

create or replace function public.request_plan_join(target_plan_id uuid)
returns public.plan_join_requests
language plpgsql
security definer
set search_path = public
as $$
declare
  target_plan public.plans%rowtype;
  result_request public.plan_join_requests%rowtype;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  select * into target_plan from public.plans where id = target_plan_id;
  if target_plan.id is null then raise exception 'plan_not_found'; end if;
  if target_plan.owner_id = auth.uid() then raise exception 'owner_already_member'; end if;
  if target_plan.visibility <> 'public'
     or target_plan.shared_to_open_community_at is null
     or target_plan.status <> 'active' then
    raise exception 'plan_request_not_available';
  end if;
  if exists (
    select 1 from public.plan_member_bans
    where plan_id = target_plan_id and user_id = auth.uid()
  ) then raise exception 'plan_member_banned'; end if;
  if exists (
    select 1 from public.plan_members
    where plan_id = target_plan_id and user_id = auth.uid() and status = 'accepted'
  ) then raise exception 'already_plan_member'; end if;

  insert into public.plan_join_requests (plan_id, requester_id, status, created_at, responded_at)
  values (target_plan_id, auth.uid(), 'pending', now(), null)
  on conflict (plan_id, requester_id) do update
  set status = 'pending', created_at = now(), responded_at = null
  returning * into result_request;
  return result_request;
end;
$$;

grant execute on function public.request_plan_join(uuid) to authenticated;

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
  target public.plan_join_requests%rowtype;
  target_plan public.plans%rowtype;
  member_count integer;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;

  select * into target
  from public.plan_join_requests
  where id = target_request_id
  for update;

  if target.id is null then raise exception 'plan_join_request_not_found'; end if;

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
  if exists (
    select 1 from public.plan_member_bans
    where plan_id = target.plan_id and user_id = target.requester_id
  ) then raise exception 'plan_member_banned'; end if;

  if accept_request then
    select count(*) into member_count
    from public.plan_members
    where plan_id = target.plan_id and status = 'accepted';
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

create or replace function public.join_public_plan(target_plan_id uuid)
returns public.plan_members
language plpgsql
security definer
set search_path = public
as $$
declare
  target_plan public.plans%rowtype;
  current_count integer;
  result_member public.plan_members%rowtype;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;

  select * into target_plan
  from public.plans
  where id = target_plan_id
  for update;

  if target_plan.id is null then raise exception 'plan_not_found'; end if;
  if target_plan.owner_id = auth.uid() then raise exception 'owner_already_member'; end if;
  if target_plan.visibility <> 'public'
     or target_plan.shared_to_open_community_at is not null
     or target_plan.status <> 'active' then
    raise exception 'direct_join_not_available';
  end if;
  if exists (
    select 1 from public.plan_member_bans
    where plan_id = target_plan_id and user_id = auth.uid()
  ) then raise exception 'plan_member_banned'; end if;

  select count(*) into current_count
  from public.plan_members
  where plan_id = target_plan_id and status = 'accepted';
  if current_count >= target_plan.capacity then raise exception 'plan_full'; end if;

  insert into public.plan_members (plan_id, user_id, status, joined_at)
  values (target_plan_id, auth.uid(), 'accepted', now())
  on conflict (plan_id, user_id) do update
  set status = 'accepted', joined_at = now()
  returning * into result_member;

  delete from public.plan_join_requests
  where plan_id = target_plan_id and requester_id = auth.uid();

  return result_member;
end;
$$;

grant execute on function public.join_public_plan(uuid) to authenticated;

create or replace function public.leave_plan(target_plan_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  if exists (
    select 1 from public.plans
    where id = target_plan_id and owner_id = auth.uid()
  ) then raise exception 'owner_cannot_leave_plan'; end if;

  delete from public.plan_members
  where plan_id = target_plan_id and user_id = auth.uid();

  delete from public.plan_join_requests
  where plan_id = target_plan_id and requester_id = auth.uid();
end;
$$;

grant execute on function public.leave_plan(uuid) to authenticated;

create or replace function public.moderate_plan_member(
  target_plan_id uuid,
  target_user_id uuid,
  ban_from_plan boolean default false
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  if not exists (
    select 1 from public.plans
    where id = target_plan_id and owner_id = auth.uid()
  ) then raise exception 'plan_owner_required'; end if;
  if target_user_id = auth.uid() then raise exception 'owner_cannot_remove_self'; end if;

  delete from public.plan_members
  where plan_id = target_plan_id and user_id = target_user_id;
  if ban_from_plan then
    insert into public.plan_member_bans (plan_id, user_id, banned_by)
    values (target_plan_id, target_user_id, auth.uid())
    on conflict (plan_id, user_id) do update
    set banned_by = auth.uid(), created_at = now();
  end if;
end;
$$;

grant execute on function public.moderate_plan_member(uuid, uuid, boolean)
to authenticated;

create or replace function public.ensure_source_conversation(
  target_source_type text,
  target_source_id uuid,
  target_title text,
  target_conversation_type text
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  target_conversation uuid;
  allowed boolean := false;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;

  if target_source_type <> 'plan'
     or target_conversation_type <> 'neighborhood' then
    raise exception 'unsupported_conversation_source';
  end if;

  select exists (
    select 1 from public.plans plan
    where plan.id = target_source_id
      and (
        plan.owner_id = auth.uid()
        or exists (
          select 1 from public.plan_members member
          where member.plan_id = plan.id
            and member.user_id = auth.uid()
            and member.status = 'accepted'
        )
      )
  ) into allowed;

  if not allowed then raise exception 'source_access_denied'; end if;

  insert into public.conversations (
    type, title, source_type, source_id, conversation_key
  )
  values (
    target_conversation_type::public.discovery_mode,
    target_title,
    target_source_type,
    target_source_id,
    target_source_type || ':' || target_source_id::text
  )
  on conflict (conversation_key) do update set title = excluded.title
  returning id into target_conversation;

  insert into public.conversation_members (
    conversation_id, user_id, left_at, hidden_at, archived_at, presence_visible
  )
  values (target_conversation, auth.uid(), null, null, null, true)
  on conflict (conversation_id, user_id) do update
  set left_at = null, hidden_at = null, presence_visible = true, rejoined_at = now();

  return target_conversation;
end;
$$;

grant execute on function public.ensure_source_conversation(text, uuid, text, text)
to authenticated;

create or replace function public.join_campus_group_conversation(
  target_group_key text,
  target_title text,
  target_group_type text
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  target_group public.campus_groups%rowtype;
  target_conversation uuid;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;

  select * into target_group
  from public.campus_groups
  where external_key = target_group_key
    and group_type = target_group_type
    and is_active
  limit 1;

  if target_group.id is null then raise exception 'campus_group_not_found'; end if;

  if not exists (
    select 1 from public.university_memberships membership
    where membership.university_id = target_group.university_id
      and membership.user_id = auth.uid()
      and membership.verification_status = 'verified'
  ) then
    raise exception 'university_verification_required';
  end if;

  insert into public.campus_group_members (group_id, user_id, left_at)
  values (target_group.id, auth.uid(), null)
  on conflict (group_id, user_id) do update set left_at = null, joined_at = now();

  insert into public.conversations (
    type, title, source_type, source_id, conversation_key
  )
  values (
    'university', target_group.name, target_group.group_type, target_group.id,
    target_group.group_type || ':' || target_group.id::text
  )
  on conflict (conversation_key) do update set title = target_group.name
  returning id into target_conversation;

  insert into public.conversation_members (
    conversation_id, user_id, left_at, hidden_at, archived_at, presence_visible
  )
  values (target_conversation, auth.uid(), null, null, null, true)
  on conflict (conversation_id, user_id) do update
  set left_at = null, hidden_at = null, presence_visible = true, rejoined_at = now();

  return target_conversation;
end;
$$;

grant execute on function public.join_campus_group_conversation(text, text, text)
to authenticated;

create or replace function public.send_conversation_message(
  target_conversation_id uuid,
  message_body text
)
returns public.messages
language plpgsql
security definer
set search_path = public
as $$
declare
  result_message public.messages%rowtype;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  if length(trim(message_body)) = 0 or length(message_body) > 2000 then
    raise exception 'invalid_message_body';
  end if;
  if not exists (
    select 1 from public.conversation_members member
    where member.conversation_id = target_conversation_id
      and member.user_id = auth.uid()
      and member.left_at is null
      and member.hidden_at is null
  ) then
    raise exception 'conversation_membership_required';
  end if;
  if exists (
    select 1
    from public.conversation_members member
    join public.user_blocks block
      on (
        (block.blocker_id = auth.uid() and block.blocked_id = member.user_id)
        or
        (block.blocker_id = member.user_id and block.blocked_id = auth.uid())
      )
    where member.conversation_id = target_conversation_id
      and member.user_id <> auth.uid()
  ) then
    raise exception 'message_blocked';
  end if;

  insert into public.messages (conversation_id, sender_id, body)
  values (target_conversation_id, auth.uid(), trim(message_body))
  returning * into result_message;
  return result_message;
end;
$$;

grant execute on function public.send_conversation_message(uuid, text)
to authenticated;

create or replace function public.leave_conversation(target_conversation_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if exists (
    select 1 from public.conversations
    where id = target_conversation_id and is_system
  ) then raise exception 'system_conversation_cannot_be_left'; end if;

  update public.conversation_members
  set left_at = now(), presence_visible = false
  where conversation_id = target_conversation_id and user_id = auth.uid();
  if not found then raise exception 'conversation_membership_not_found'; end if;
end;
$$;

create or replace function public.rejoin_conversation(target_conversation_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.conversation_members
  set left_at = null, hidden_at = null, archived_at = null,
      presence_visible = true, rejoined_at = now()
  where conversation_id = target_conversation_id and user_id = auth.uid();
  if not found then raise exception 'conversation_membership_not_found'; end if;
end;
$$;

grant execute on function public.leave_conversation(uuid) to authenticated;
grant execute on function public.rejoin_conversation(uuid) to authenticated;


-- Token ownership can move safely when another account signs in on the same
-- browser/device. The client never needs service-role access.
create or replace function public.register_device_token(
  target_token text,
  target_platform text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  if length(trim(target_token)) < 16 then raise exception 'invalid_device_token'; end if;
  if target_platform not in ('web','android','ios','macos','windows','linux','fuchsia') then
    raise exception 'invalid_device_platform';
  end if;

  delete from public.device_tokens where token = trim(target_token);
  insert into public.device_tokens (user_id, token, platform, last_seen_at)
  values (auth.uid(), trim(target_token), target_platform, now());
end;
$$;

grant execute on function public.register_device_token(text, text)
to authenticated;

-- Missing owner/delete and notification policies required by the live stores.
do $$
begin
  if not exists (
    select 1 from pg_policies where schemaname = 'public'
      and tablename = 'plans' and policyname = 'owners delete own plans'
  ) then
    create policy "owners delete own plans"
    on public.plans for delete to authenticated
    using (owner_id = auth.uid());
  end if;
  if not exists (
    select 1 from pg_policies where schemaname = 'public'
      and tablename = 'notifications' and policyname = 'users delete own notifications'
  ) then
    create policy "users delete own notifications"
    on public.notifications for delete to authenticated
    using (user_id = auth.uid());
  end if;
end
$$;

-- A message creates an authoritative in-app notification for active recipients.
create or replace function public.notify_new_message()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  sender_name text;
  conversation_title text;
  recipient record;
begin
  select display_name into sender_name from public.profiles where id = new.sender_id;
  select title into conversation_title from public.conversations where id = new.conversation_id;

  for recipient in
    select member.user_id
    from public.conversation_members member
    where member.conversation_id = new.conversation_id
      and member.user_id <> new.sender_id
      and member.left_at is null
      and member.hidden_at is null
  loop
    insert into public.notifications (user_id, title, body, type, data)
    values (
      recipient.user_id,
      coalesce(nullif(conversation_title, ''), 'Yeni mesaj'),
      coalesce(nullif(sender_name, ''), 'Bir kullanıcı') || ': ' || left(new.body, 120),
      'message',
      jsonb_build_object(
        'action_route', '/chat/room/' || new.conversation_id::text,
        'reference_id', new.conversation_id::text,
        'actor_user_id', new.sender_id::text
      )
    );
  end loop;
  return new;
end;
$$;

drop trigger if exists messages_create_notification on public.messages;
create trigger messages_create_notification
after insert on public.messages
for each row execute procedure public.notify_new_message();

-- Realtime publication is idempotent through guarded dynamic SQL.
do $$
declare
  table_name text;
begin
  foreach table_name in array array[
    'friend_requests','friendships','friend_invites','duo_invites',
    'duo_lobbies','duo_lobby_members','conversations','conversation_members',
    'messages','message_receipts','message_user_hides','plans','plan_members',
    'plan_join_requests','plan_member_bans','campus_posts','campus_post_likes',
    'campus_post_comments','campus_comment_likes','open_community_posts',
    'open_community_post_likes','open_community_comments',
    'open_community_comment_likes','notifications'
  ]
  loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = table_name
    ) then
      execute format('alter publication supabase_realtime add table public.%I', table_name);
    end if;
  end loop;
end
$$;

commit;
