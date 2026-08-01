begin;

-- Conversation lifecycle: archive/hide are per-user states. System rooms are
-- protected from local archive/delete actions.
alter table public.conversations
  add column if not exists is_system boolean not null default false;

alter table public.conversation_members
  add column if not exists archived_at timestamptz;

create index if not exists conversation_members_user_archive_idx
  on public.conversation_members (user_id, archived_at, hidden_at);

-- Delivery/read is recipient-specific. A sender's UI must derive ticks from
-- actual receipt rows; it must never simulate delivery or read events.
create table if not exists public.message_receipts (
  message_id uuid not null references public.messages(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  delivered_at timestamptz,
  read_at timestamptz,
  primary key (message_id, user_id),
  constraint message_receipt_read_requires_delivery
    check (read_at is null or delivered_at is not null)
);

create index if not exists message_receipts_user_idx
  on public.message_receipts (user_id, read_at, delivered_at);

alter table public.message_receipts enable row level security;

create policy "conversation members read message receipts"
on public.message_receipts for select to authenticated
using (
  exists (
    select 1
    from public.messages message
    where message.id = message_receipts.message_id
      and public.is_conversation_member(message.conversation_id)
  )
);

create policy "recipients create own message receipts"
on public.message_receipts for insert to authenticated
with check (
  user_id = auth.uid()
  and exists (
    select 1
    from public.messages message
    where message.id = message_receipts.message_id
      and message.sender_id <> auth.uid()
      and public.is_conversation_member(message.conversation_id)
  )
);

create policy "recipients update own message receipts"
on public.message_receipts for update to authenticated
using (user_id = auth.uid())
with check (user_id = auth.uid());

create or replace function public.mark_message_delivered(target_message_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'authentication_required';
  end if;

  if not exists (
    select 1
    from public.messages message
    where message.id = target_message_id
      and message.sender_id <> auth.uid()
      and public.is_conversation_member(message.conversation_id)
  ) then
    raise exception 'message_access_denied';
  end if;

  insert into public.message_receipts (message_id, user_id, delivered_at)
  values (target_message_id, auth.uid(), now())
  on conflict (message_id, user_id) do update
  set delivered_at = coalesce(public.message_receipts.delivered_at, excluded.delivered_at);
end;
$$;

create or replace function public.mark_message_read(target_message_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'authentication_required';
  end if;

  if not exists (
    select 1
    from public.messages message
    where message.id = target_message_id
      and message.sender_id <> auth.uid()
      and public.is_conversation_member(message.conversation_id)
  ) then
    raise exception 'message_access_denied';
  end if;

  insert into public.message_receipts (
    message_id,
    user_id,
    delivered_at,
    read_at
  )
  values (target_message_id, auth.uid(), now(), now())
  on conflict (message_id, user_id) do update
  set delivered_at = coalesce(public.message_receipts.delivered_at, excluded.delivered_at),
      read_at = coalesce(public.message_receipts.read_at, excluded.read_at);
end;
$$;

grant execute on function public.mark_message_delivered(uuid) to authenticated;
grant execute on function public.mark_message_read(uuid) to authenticated;

create or replace function public.archive_conversation(target_conversation_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if exists (
    select 1 from public.conversations
    where id = target_conversation_id and is_system
  ) then
    raise exception 'system_conversation_cannot_be_archived';
  end if;

  update public.conversation_members
  set archived_at = now()
  where conversation_id = target_conversation_id
    and user_id = auth.uid();

  if not found then
    raise exception 'conversation_membership_not_found';
  end if;
end;
$$;

create or replace function public.unarchive_conversation(target_conversation_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.conversation_members
  set archived_at = null
  where conversation_id = target_conversation_id
    and user_id = auth.uid();

  if not found then
    raise exception 'conversation_membership_not_found';
  end if;
end;
$$;

create or replace function public.hide_conversation(target_conversation_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if exists (
    select 1 from public.conversations
    where id = target_conversation_id and is_system
  ) then
    raise exception 'system_conversation_cannot_be_hidden';
  end if;

  update public.conversation_members
  set hidden_at = now(),
      archived_at = null,
      presence_visible = false
  where conversation_id = target_conversation_id
    and user_id = auth.uid();

  if not found then
    raise exception 'conversation_membership_not_found';
  end if;
end;
$$;

grant execute on function public.archive_conversation(uuid) to authenticated;
grant execute on function public.unarchive_conversation(uuid) to authenticated;
grant execute on function public.hide_conversation(uuid) to authenticated;

-- Sender hard-delete is the production equivalent of "Herkesten sil". Per-user
-- deletion remains in message_user_hides.
create policy "senders delete own messages"
on public.messages for delete to authenticated
using (sender_id = auth.uid());

-- Nested campus replies and comment likes.
alter table public.campus_post_comments
  add column if not exists parent_comment_id uuid
  references public.campus_post_comments(id) on delete cascade;

create index if not exists campus_comments_parent_idx
  on public.campus_post_comments (parent_comment_id, created_at);

create table if not exists public.campus_comment_likes (
  comment_id uuid not null references public.campus_post_comments(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (comment_id, user_id)
);

alter table public.campus_comment_likes enable row level security;

create or replace function public.validate_campus_comment_parent()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  parent_post_id uuid;
begin
  if new.parent_comment_id is null then
    return new;
  end if;

  if new.parent_comment_id = new.id then
    raise exception 'comment_cannot_reply_to_itself';
  end if;

  select post_id into parent_post_id
  from public.campus_post_comments
  where id = new.parent_comment_id;

  if parent_post_id is null or parent_post_id <> new.post_id then
    raise exception 'parent_comment_must_belong_to_same_post';
  end if;

  if exists (
    with recursive ancestors as (
      select id, parent_comment_id
      from public.campus_post_comments
      where id = new.parent_comment_id
      union all
      select comment.id, comment.parent_comment_id
      from public.campus_post_comments comment
      join ancestors on comment.id = ancestors.parent_comment_id
    )
    select 1 from ancestors where id = new.id
  ) then
    raise exception 'comment_reply_cycle';
  end if;

  return new;
end;
$$;

drop trigger if exists validate_campus_comment_parent_trigger
on public.campus_post_comments;

create trigger validate_campus_comment_parent_trigger
before insert or update of parent_comment_id, post_id
on public.campus_post_comments
for each row execute function public.validate_campus_comment_parent();

create policy "verified students read campus comment likes"
on public.campus_comment_likes for select to authenticated
using (
  exists (
    select 1
    from public.campus_post_comments comment
    join public.campus_posts post on post.id = comment.post_id
    join public.university_memberships membership
      on membership.university_id = post.university_id
    where comment.id = campus_comment_likes.comment_id
      and membership.user_id = auth.uid()
      and membership.verification_status = 'verified'
  )
);

create policy "users manage own campus comment likes"
on public.campus_comment_likes for all to authenticated
using (user_id = auth.uid())
with check (
  user_id = auth.uid()
  and exists (
    select 1
    from public.campus_post_comments comment
    join public.campus_posts post on post.id = comment.post_id
    join public.university_memberships membership
      on membership.university_id = post.university_id
    where comment.id = campus_comment_likes.comment_id
      and membership.user_id = auth.uid()
      and membership.verification_status = 'verified'
  )
);

-- Replace the older soft-delete policy. User-generated posts/comments disappear
-- completely from the feed when their author deletes them.
drop policy if exists "authors soft delete own campus comments"
on public.campus_post_comments;

create policy "authors delete own campus comments"
on public.campus_post_comments for delete to authenticated
using (author_id = auth.uid());

create policy "authors delete own campus posts"
on public.campus_posts for delete to authenticated
using (author_id = auth.uid());

-- Persistent notification metadata and event reminder scheduling state.
alter table public.notifications
  add column if not exists is_persistent boolean not null default false,
  add column if not exists action_route text,
  add column if not exists countdown_target_at timestamptz;

create index if not exists notifications_user_pinned_idx
  on public.notifications (
    user_id,
    is_persistent desc,
    countdown_target_at,
    created_at desc
  );

create policy "users delete own nonpersistent notifications"
on public.notifications for delete to authenticated
using (user_id = auth.uid() and not is_persistent);

alter table public.city_event_saves
  add column if not exists reminder_enabled boolean not null default true,
  add column if not exists remind_at timestamptz,
  add column if not exists notified_at timestamptz;

-- Correct a policy typo from the initial schema before the database goes live.
drop policy if exists "users read own reports" on public.reports;
create policy "users read own reports"
on public.reports for select to authenticated
using (reporter_id = auth.uid());

-- Enable the tables needed for cross-device receipt, archive, comment and
-- notification updates when the Supabase Realtime publication exists.
do $$
declare
  target_table text;
begin
  if exists (
    select 1 from pg_publication where pubname = 'supabase_realtime'
  ) then
    foreach target_table in array array[
      'messages',
      'message_receipts',
      'conversation_members',
      'campus_post_comments',
      'campus_comment_likes',
      'notifications',
      'city_event_saves'
    ]
    loop
      if not exists (
        select 1
        from pg_publication_tables
        where pubname = 'supabase_realtime'
          and schemaname = 'public'
          and tablename = target_table
      ) then
        execute format(
          'alter publication supabase_realtime add table public.%I',
          target_table
        );
      end if;
    end loop;
  end if;
end;
$$;

alter table public.message_receipts replica identity full;
alter table public.conversation_members replica identity full;
alter table public.notifications replica identity full;

commit;
