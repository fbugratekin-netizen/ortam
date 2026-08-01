begin;

create table if not exists public.city_event_saves (
  event_id uuid not null references public.city_events(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  saved_at timestamptz not null default now(),
  primary key (event_id, user_id)
);

alter table public.city_event_saves enable row level security;

create policy "users manage own saved city events"
on public.city_event_saves for all to authenticated
using (user_id = auth.uid())
with check (user_id = auth.uid());

-- Only exposes the minimum data required to render an authenticated invite
-- preview. The raw invite tables remain protected by RLS.
create or replace function public.preview_duo_invite(target_token text)
returns table (
  invite_token text,
  inviter_id uuid,
  inviter_name text,
  invite_status text,
  expires_at timestamptz
)
language sql
security definer
set search_path = public
as $$
  select
    invite.invite_token,
    invite.inviter_id,
    coalesce(profile.display_name, 'ORTAM kullanıcısı'),
    invite.status,
    invite.expires_at
  from public.duo_invites invite
  left join public.profiles profile on profile.id = invite.inviter_id
  where invite.invite_token = upper(trim(target_token))
    and invite.status = 'pending'
    and invite.expires_at > now()
  limit 1;
$$;

create or replace function public.accept_duo_invite(target_token text)
returns table (
  lobby_id uuid,
  inviter_id uuid,
  invite_status text
)
language plpgsql
security definer
set search_path = public
as $$
declare
  target_invite public.duo_invites%rowtype;
begin
  if auth.uid() is null then
    raise exception 'authentication_required';
  end if;

  select * into target_invite
  from public.duo_invites
  where invite_token = upper(trim(target_token))
  for update;

  if not found then
    raise exception 'invite_not_found';
  end if;
  if target_invite.status <> 'pending' then
    raise exception 'invite_not_pending';
  end if;
  if target_invite.expires_at <= now() then
    update public.duo_invites
    set status = 'expired'
    where id = target_invite.id;
    raise exception 'invite_expired';
  end if;
  if target_invite.inviter_id = auth.uid() then
    raise exception 'cannot_accept_own_invite';
  end if;

  insert into public.duo_lobby_members (lobby_id, user_id)
  values (target_invite.lobby_id, auth.uid())
  on conflict (lobby_id, user_id) do nothing;

  update public.duo_invites
  set accepted_by = auth.uid(),
      accepted_at = now(),
      status = 'accepted'
  where id = target_invite.id;

  update public.duo_lobbies
  set status = 'ready'
  where id = target_invite.lobby_id;

  return query
  select target_invite.lobby_id, target_invite.inviter_id, 'accepted'::text;
end;
$$;

create or replace function public.preview_friend_invite(target_token text)
returns table (
  invite_token text,
  inviter_id uuid,
  inviter_name text,
  invite_status text,
  expires_at timestamptz
)
language sql
security definer
set search_path = public
as $$
  select
    invite.invite_token,
    invite.inviter_id,
    coalesce(profile.display_name, 'ORTAM kullanıcısı'),
    invite.status,
    invite.expires_at
  from public.friend_invites invite
  left join public.profiles profile on profile.id = invite.inviter_id
  where invite.invite_token = upper(trim(target_token))
    and invite.status = 'pending'
    and invite.expires_at > now()
  limit 1;
$$;

create or replace function public.accept_friend_invite(target_token text)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  target_invite public.friend_invites%rowtype;
begin
  if auth.uid() is null then
    raise exception 'authentication_required';
  end if;

  select * into target_invite
  from public.friend_invites
  where invite_token = upper(trim(target_token))
  for update;

  if not found then
    raise exception 'invite_not_found';
  end if;
  if target_invite.status <> 'pending' then
    raise exception 'invite_not_pending';
  end if;
  if target_invite.expires_at <= now() then
    update public.friend_invites
    set status = 'expired'
    where id = target_invite.id;
    raise exception 'invite_expired';
  end if;
  if target_invite.inviter_id = auth.uid() then
    raise exception 'cannot_accept_own_invite';
  end if;

  insert into public.friendships (user_id, friend_id)
  values
    (target_invite.inviter_id, auth.uid()),
    (auth.uid(), target_invite.inviter_id)
  on conflict (user_id, friend_id) do nothing;

  update public.friend_invites
  set accepted_by = auth.uid(),
      accepted_at = now(),
      status = 'accepted'
  where id = target_invite.id;

  return target_invite.inviter_id;
end;
$$;

grant execute on function public.preview_duo_invite(text) to authenticated;
grant execute on function public.accept_duo_invite(text) to authenticated;
grant execute on function public.preview_friend_invite(text) to authenticated;
grant execute on function public.accept_friend_invite(text) to authenticated;

commit;
