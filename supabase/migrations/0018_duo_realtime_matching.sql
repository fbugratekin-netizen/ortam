begin;

alter table public.duo_lobby_members
  add column if not exists is_ready boolean not null default false,
  add column if not exists ready_updated_at timestamptz;

create table if not exists public.duo_search_queue (
  lobby_id uuid primary key references public.duo_lobbies(id) on delete cascade,
  owner_id uuid not null references public.profiles(id) on delete cascade,
  purpose text not null,
  min_age smallint not null check (min_age between 18 and 65),
  max_age smallint not null check (max_age between min_age and 65),
  max_distance_km smallint not null check (max_distance_km between 1 and 50),
  verified_only boolean not null default true,
  preferred_neighborhood_id uuid references public.neighborhoods(id) on delete set null,
  status text not null default 'waiting' check (status in ('waiting','matched','ready','cancelled')),
  opponent_lobby_id uuid references public.duo_lobbies(id) on delete set null,
  match_id uuid references public.matches(id) on delete set null,
  conversation_id uuid references public.conversations(id) on delete set null,
  expires_at timestamptz not null default (now() + interval '3 minutes'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.duo_match_approvals (
  match_id uuid not null references public.matches(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  approved boolean not null default false,
  approved_at timestamptz,
  expires_at timestamptz not null,
  primary key(match_id, user_id)
);

alter table public.duo_search_queue enable row level security;
alter table public.duo_match_approvals enable row level security;
create policy duo_queue_members_read on public.duo_search_queue for select to authenticated
using (exists(select 1 from public.duo_lobby_members m where m.lobby_id = duo_search_queue.lobby_id and m.user_id = auth.uid()));
create policy duo_approvals_members_read on public.duo_match_approvals for select to authenticated
using (public.is_match_member(match_id));

create or replace function public.set_my_duo_ready(target_lobby_id uuid, target_ready boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  update public.duo_lobby_members set is_ready = target_ready, ready_updated_at = now()
  where lobby_id = target_lobby_id and user_id = auth.uid();
  if not found then raise exception 'not_lobby_member'; end if;
  if not target_ready then perform public.cancel_duo_search(target_lobby_id); end if;
end;
$$;

create or replace function public.get_my_duo_lobby_state(target_lobby_id uuid)
returns table(
  lobby_id uuid, member_count integer, ready_count integer,
  search_status text, match_id uuid, opponent_lobby_id uuid,
  conversation_id uuid, expires_at timestamptz
) language sql stable security definer set search_path = public as $$
  select lobby.id,
    (select count(*)::integer from public.duo_lobby_members m where m.lobby_id = lobby.id),
    (select count(*)::integer from public.duo_lobby_members m where m.lobby_id = lobby.id and m.is_ready),
    coalesce(queue.status, 'idle'), queue.match_id, queue.opponent_lobby_id,
    queue.conversation_id, coalesce(queue.expires_at, lobby.expires_at)
  from public.duo_lobbies lobby
  left join public.duo_search_queue queue on queue.lobby_id = lobby.id
  where lobby.id = target_lobby_id
    and exists(select 1 from public.duo_lobby_members own where own.lobby_id = lobby.id and own.user_id = auth.uid());
$$;

create or replace function public.start_duo_search(
  target_lobby_id uuid, target_purpose text, target_min_age smallint,
  target_max_age smallint, target_max_distance_km smallint,
  target_verified_only boolean, target_neighborhood_id uuid default null
) returns table(search_status text, match_id uuid, opponent_lobby_id uuid)
language plpgsql security definer set search_path = public as $$
declare candidate public.duo_search_queue%rowtype; target_match_id uuid;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  if target_min_age < 18 or target_max_age < target_min_age or target_max_age > 65 then raise exception 'invalid_age_range'; end if;
  if target_max_distance_km not between 1 and 50 then raise exception 'invalid_distance'; end if;
  if nullif(btrim(target_purpose), '') is null then raise exception 'purpose_required'; end if;
  if not exists(select 1 from public.duo_lobby_members m where m.lobby_id = target_lobby_id and m.user_id = auth.uid()) then raise exception 'not_lobby_member'; end if;
  if (select count(*) from public.duo_lobby_members where lobby_id = target_lobby_id) <> 2
    or (select count(*) from public.duo_lobby_members where lobby_id = target_lobby_id and is_ready) <> 2 then raise exception 'duo_not_ready'; end if;

  -- Both devices mark themselves ready, but only the lobby owner mutates the
  -- shared queue. The invited member subscribes to the same Realtime row.
  if not exists(select 1 from public.duo_lobbies where id=target_lobby_id and owner_id=auth.uid()) then
    return query select
      coalesce((select status from public.duo_search_queue where lobby_id=target_lobby_id),'waiting')::text,
      (select queue.match_id from public.duo_search_queue queue where queue.lobby_id=target_lobby_id),
      (select queue.opponent_lobby_id from public.duo_search_queue queue where queue.lobby_id=target_lobby_id);
    return;
  end if;
  perform pg_advisory_xact_lock(hashtext('ortam_duo_match_queue'));

  update public.matches set status = 'cancelled' where status = 'pending' and id in
    (select match_id from public.duo_search_queue where expires_at <= now() and match_id is not null);
  update public.duo_search_queue set status = 'cancelled', opponent_lobby_id = null,
    match_id = null, conversation_id = null, updated_at = now()
  where expires_at <= now() and status in ('waiting','matched');

  insert into public.duo_search_queue(lobby_id,owner_id,purpose,min_age,max_age,max_distance_km,verified_only,preferred_neighborhood_id,status,expires_at,updated_at)
  values(target_lobby_id, auth.uid(), btrim(target_purpose), target_min_age,target_max_age,target_max_distance_km,target_verified_only,target_neighborhood_id,'waiting',now()+interval '3 minutes',now())
  on conflict(lobby_id) do update set owner_id=excluded.owner_id,purpose=excluded.purpose,
    min_age=excluded.min_age,max_age=excluded.max_age,max_distance_km=excluded.max_distance_km,
    verified_only=excluded.verified_only,preferred_neighborhood_id=excluded.preferred_neighborhood_id,
    status='waiting',opponent_lobby_id=null,match_id=null,conversation_id=null,expires_at=excluded.expires_at,updated_at=now();

  select queue.* into candidate from public.duo_search_queue queue
  where queue.lobby_id <> target_lobby_id and queue.status='waiting' and queue.expires_at>now()
    and queue.purpose=btrim(target_purpose)
    and (target_neighborhood_id is null or queue.preferred_neighborhood_id is null or target_neighborhood_id=queue.preferred_neighborhood_id)
    and (select count(*) from public.duo_lobby_members m where m.lobby_id=queue.lobby_id)=2
    and (select count(*) from public.duo_lobby_members m where m.lobby_id=queue.lobby_id and m.is_ready)=2
    and not exists(select 1 from public.duo_lobby_members ours join public.duo_lobby_members theirs on theirs.user_id=ours.user_id where ours.lobby_id=target_lobby_id and theirs.lobby_id=queue.lobby_id)
    and not exists (
      select 1 from public.duo_lobby_members ours cross join public.duo_lobby_members theirs
      join public.user_blocks b on (b.blocker_id=ours.user_id and b.blocked_id=theirs.user_id) or (b.blocker_id=theirs.user_id and b.blocked_id=ours.user_id)
      where ours.lobby_id=target_lobby_id and theirs.lobby_id=queue.lobby_id
    )
    and not exists (
      select 1 from public.duo_lobby_members m join public.profiles p on p.id=m.user_id
      where m.lobby_id=queue.lobby_id and (p.is_suspended or p.age not between target_min_age and target_max_age
        or (target_verified_only and p.verification_status <> 'verified')
        or not coalesce((select allow_discovery from public.privacy_settings s where s.user_id=p.id),true))
    )
    and not exists (
      select 1 from public.duo_lobby_members m join public.profiles p on p.id=m.user_id
      where m.lobby_id=target_lobby_id and (p.age not between queue.min_age and queue.max_age
        or (queue.verified_only and p.verification_status <> 'verified'))
    )
    and not exists (
      select 1 from public.duo_lobby_members ours cross join public.duo_lobby_members theirs
      where ours.lobby_id=target_lobby_id and theirs.lobby_id=queue.lobby_id
        and not public.within_discovery_distance(ours.user_id,theirs.user_id,least(target_max_distance_km::integer,queue.max_distance_km::integer))
    )
    and not exists (
      select 1 from public.duo_lobby_members ours join public.profiles op on op.id=ours.user_id
      cross join public.duo_lobby_members theirs join public.profiles tp on tp.id=theirs.user_id
      where ours.lobby_id=target_lobby_id and theirs.lobby_id=queue.lobby_id and (
        (coalesce(cardinality((select preferred_genders from public.discovery_preferences where user_id=ours.user_id)),0)>0
          and not (tp.gender=any(coalesce((select preferred_genders from public.discovery_preferences where user_id=ours.user_id),'{}'::text[]))))
        or (coalesce(cardinality((select preferred_genders from public.discovery_preferences where user_id=theirs.user_id)),0)>0
          and not (op.gender=any(coalesce((select preferred_genders from public.discovery_preferences where user_id=theirs.user_id),'{}'::text[]))))
      )
    )
  order by (
    select coalesce(sum(cardinality(array(select unnest(op.interests) intersect select unnest(tp.interests)))),0)
    from public.duo_lobby_members ours join public.profiles op on op.id=ours.user_id
    cross join public.duo_lobby_members theirs join public.profiles tp on tp.id=theirs.user_id
    where ours.lobby_id=target_lobby_id and theirs.lobby_id=queue.lobby_id
  ) desc, queue.created_at for update skip locked limit 1;

  if candidate.lobby_id is null then return query select 'waiting'::text,null::uuid,null::uuid; return; end if;
  insert into public.matches(mode,status,expires_at) values('duo','pending',now()+interval '3 minutes') returning id into target_match_id;
  insert into public.match_members(match_id,user_id)
  select target_match_id,user_id from public.duo_lobby_members where lobby_id in(target_lobby_id,candidate.lobby_id);
  insert into public.duo_match_approvals(match_id,user_id,expires_at)
  select target_match_id,user_id,now()+interval '3 minutes' from public.duo_lobby_members where lobby_id in(target_lobby_id,candidate.lobby_id);
  update public.duo_search_queue set status='matched',opponent_lobby_id=candidate.lobby_id,match_id=target_match_id,expires_at=now()+interval '3 minutes',updated_at=now() where lobby_id=target_lobby_id;
  update public.duo_search_queue set status='matched',opponent_lobby_id=target_lobby_id,match_id=target_match_id,expires_at=now()+interval '3 minutes',updated_at=now() where lobby_id=candidate.lobby_id;
  return query select 'matched'::text,target_match_id,candidate.lobby_id;
end;
$$;

create or replace function public.approve_duo_match(target_match_id uuid)
returns table(approved_count integer, required_count integer, conversation_id uuid)
language plpgsql security definer set search_path = public as $$
declare total integer; accepted integer; room_id uuid;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  if not public.is_match_member(target_match_id) then raise exception 'not_match_member'; end if;
  if exists(select 1 from public.duo_match_approvals where match_id=target_match_id and expires_at<=now()) then
    update public.matches set status='cancelled' where id=target_match_id and status='pending';
    update public.duo_search_queue set status='cancelled',match_id=null,opponent_lobby_id=null,updated_at=now() where match_id=target_match_id;
    raise exception 'duo_approval_expired';
  end if;
  update public.duo_match_approvals set approved=true,approved_at=coalesce(approved_at,now()) where match_id=target_match_id and user_id=auth.uid();
  select count(*),count(*) filter(where approved) into total,accepted from public.duo_match_approvals where match_id=target_match_id;
  if total=4 and accepted=4 then
    insert into public.conversations(match_id,type,title,conversation_key)
    values(target_match_id,'duo','Duo eşleşmesi','duo-match:'||target_match_id::text)
    on conflict(conversation_key) do update set match_id=excluded.match_id returning id into room_id;
    insert into public.conversation_members(conversation_id,user_id,presence_visible)
    select room_id,user_id,true from public.match_members where match_id=target_match_id
    on conflict(conversation_id,user_id) do update set left_at=null,hidden_at=null,presence_visible=true,rejoined_at=now();
    update public.matches set status='active' where id=target_match_id;
    update public.duo_search_queue set status='ready',conversation_id=room_id,updated_at=now() where match_id=target_match_id;
  else select conversation_id into room_id from public.duo_search_queue where match_id=target_match_id limit 1; end if;
  return query select accepted,total,room_id;
end;
$$;

create or replace function public.cancel_duo_search(target_lobby_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare target_match uuid;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  if not exists(select 1 from public.duo_lobby_members where lobby_id=target_lobby_id and user_id=auth.uid()) then raise exception 'not_lobby_member'; end if;
  select match_id into target_match from public.duo_search_queue where lobby_id=target_lobby_id;
  if target_match is not null then
    update public.matches set status='cancelled' where id=target_match and status='pending';
    update public.duo_search_queue set status=case when lobby_id=target_lobby_id then 'cancelled' else 'waiting' end,
      match_id=null,opponent_lobby_id=null,conversation_id=null,expires_at=now()+interval '3 minutes',updated_at=now()
    where match_id=target_match;
  else update public.duo_search_queue set status='cancelled',updated_at=now() where lobby_id=target_lobby_id; end if;
end;
$$;

revoke all on function public.set_my_duo_ready(uuid,boolean) from public;
revoke all on function public.get_my_duo_lobby_state(uuid) from public;
revoke all on function public.start_duo_search(uuid,text,smallint,smallint,smallint,boolean,uuid) from public;
revoke all on function public.approve_duo_match(uuid) from public;
revoke all on function public.cancel_duo_search(uuid) from public;
grant execute on function public.set_my_duo_ready(uuid,boolean) to authenticated;
grant execute on function public.get_my_duo_lobby_state(uuid) to authenticated;
grant execute on function public.start_duo_search(uuid,text,smallint,smallint,smallint,boolean,uuid) to authenticated;
grant execute on function public.approve_duo_match(uuid) to authenticated;
grant execute on function public.cancel_duo_search(uuid) to authenticated;

create index if not exists duo_search_waiting_idx on public.duo_search_queue(status,purpose,created_at) where status='waiting';
alter table public.duo_search_queue replica identity full;
alter table public.duo_match_approvals replica identity full;
do $$ begin
  if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='duo_search_queue') then alter publication supabase_realtime add table public.duo_search_queue; end if;
  if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='duo_match_approvals') then alter publication supabase_realtime add table public.duo_match_approvals; end if;
end $$;

commit;
