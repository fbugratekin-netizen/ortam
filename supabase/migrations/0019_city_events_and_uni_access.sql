begin;

create or replace function public.toggle_my_city_event_save(target_event_id uuid)
returns boolean language plpgsql security definer set search_path = public as $$
declare event_start timestamptz; is_saved boolean;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  select starts_at into event_start from public.city_events
  where id=target_event_id and status='published' and starts_at>now();
  if event_start is null then raise exception 'event_not_available'; end if;
  delete from public.city_event_saves where event_id=target_event_id and user_id=auth.uid();
  if found then return false; end if;
  insert into public.city_event_saves(event_id,user_id,reminder_enabled,remind_at)
  values(target_event_id,auth.uid(),true,greatest(now(),event_start-interval '1 hour'));
  is_saved := true;
  return is_saved;
end;
$$;
revoke all on function public.toggle_my_city_event_save(uuid) from public;
grant execute on function public.toggle_my_city_event_save(uuid) to authenticated;

create index if not exists city_events_live_city_start_idx
on public.city_events(city, starts_at) where status='published';

insert into public.campus_groups (university_id, group_type, name, external_key)
select id, 'community', name || ' Genel', external_key || '_genel'
from public.universities
where is_active and external_key is not null
on conflict (external_key) do update
set name = excluded.name, university_id = excluded.university_id, is_active = true;

create or replace function public.set_my_university(target_university_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare target_name text; verified_university uuid;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  select name into target_name from public.universities
  where id=target_university_id and is_active;
  if target_name is null then raise exception 'university_not_available'; end if;
  select university_id into verified_university from public.university_memberships
  where user_id=auth.uid() and verification_status='verified' limit 1;
  if verified_university is not null and verified_university<>target_university_id then
    raise exception 'verified_university_cannot_be_changed';
  end if;
  update public.profiles
  set university_id=target_university_id, university_label=target_name, updated_at=now()
  where id=auth.uid();
  insert into public.university_memberships(university_id,user_id,verification_status)
  values(target_university_id,auth.uid(),'pending')
  on conflict (university_id,user_id) do update
  set verification_status=case
    when public.university_memberships.verification_status='verified' then 'verified'
    else 'pending' end;
end;
$$;
revoke all on function public.set_my_university(uuid) from public;
grant execute on function public.set_my_university(uuid) to authenticated;

create or replace function public.get_my_university_access()
returns jsonb language sql stable security definer set search_path = public as $$
  with mine as (
    select p.university_id,
      coalesce(m.verification_status, 'not_requested') as verification_status
    from public.profiles p
    left join public.university_memberships m
      on m.university_id=p.university_id and m.user_id=p.id
    where p.id=auth.uid()
  ), university_rows as (
    select u.id, u.external_key, u.name, u.city,
      (u.id=mine.university_id) as is_selected,
      case when u.id=mine.university_id then mine.verification_status
           else 'not_requested' end as verification_status
    from public.universities u cross join mine
    where u.is_active and u.external_key is not null
    order by (u.id=mine.university_id) desc, u.name
  ), group_rows as (
    select g.id, g.external_key, g.group_type, g.name,
      count(gm.user_id) filter (where gm.left_at is null) as member_count
    from public.campus_groups g
    join mine on mine.university_id=g.university_id
      and mine.verification_status='verified'
    left join public.campus_group_members gm on gm.group_id=g.id
    where g.is_active and g.external_key is not null
    group by g.id
    order by g.group_type, g.name
  )
  select jsonb_build_object(
    'universities', coalesce((select jsonb_agg(to_jsonb(university_rows)) from university_rows), '[]'::jsonb),
    'groups', coalesce((select jsonb_agg(to_jsonb(group_rows)) from group_rows), '[]'::jsonb)
  );
$$;
revoke all on function public.get_my_university_access() from public;
grant execute on function public.get_my_university_access() to authenticated;

create or replace function public.sync_friend_request_notification_state()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if old.status='pending' and new.status in ('accepted','declined','cancelled') then
    update public.notifications
    set data=jsonb_set(coalesce(data,'{}'::jsonb),'{actionState}',to_jsonb(new.status)),
        read_at=now()
    where user_id=new.receiver_id and type='friend_request'
      and coalesce(data->>'requestId',data->>'request_id')=new.id::text;
  end if;
  return new;
end;
$$;
drop trigger if exists sync_friend_request_notification_state_trigger
on public.friend_requests;
create trigger sync_friend_request_notification_state_trigger
after update of status on public.friend_requests
for each row execute function public.sync_friend_request_notification_state();

create or replace function public.sync_plan_request_notification_state()
returns trigger language plpgsql security definer set search_path = public as $$
declare owner_id uuid;
begin
  if old.status='pending' and new.status in ('accepted','declined','cancelled') then
    select plans.owner_id into owner_id from public.plans where id=new.plan_id;
    update public.notifications
    set data=jsonb_set(coalesce(data,'{}'::jsonb),'{actionState}',to_jsonb(new.status)),
        read_at=now()
    where user_id=owner_id and type='plan_join_request'
      and coalesce(data->>'requestId',data->>'request_id')=new.id::text;
  end if;
  return new;
end;
$$;
drop trigger if exists sync_plan_request_notification_state_trigger
on public.plan_join_requests;
create trigger sync_plan_request_notification_state_trigger
after update of status on public.plan_join_requests
for each row execute function public.sync_plan_request_notification_state();

create or replace function public.expire_my_stale_calls()
returns integer language plpgsql security definer set search_path = public as $$
declare affected integer;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  update public.call_sessions
  set status='missed', ended_at=coalesce(ended_at,now())
  where (caller_id=auth.uid() or receiver_id=auth.uid())
    and status in ('creating','ringing','connecting')
    and created_at<now()-interval '2 minutes';
  get diagnostics affected = row_count;
  return affected;
end;
$$;
revoke all on function public.expire_my_stale_calls() from public;
grant execute on function public.expire_my_stale_calls() to authenticated;

create or replace function public.sync_call_notification_state()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if old.status is distinct from new.status then
    update public.notifications
    set data=jsonb_set(
          coalesce(data,'{}'::jsonb),
          '{action_state}',
          to_jsonb(case when new.status='connected' then 'accepted' else new.status end)
        ),
        read_at=case
          when new.status in ('connected','rejected','missed','busy','cancelled','ended','failed')
          then now() else read_at end
    where user_id=new.receiver_id and type='incoming_call'
      and data->>'call_id'=new.id::text;
  end if;
  return new;
end;
$$;
drop trigger if exists sync_call_notification_state_trigger
on public.call_sessions;
create trigger sync_call_notification_state_trigger
after update of status on public.call_sessions
for each row execute function public.sync_call_notification_state();

commit;
