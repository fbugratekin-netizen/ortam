begin;

-- Discovery preferences shared by Tekli, Duo and Uni.
alter table public.discovery_preferences
  add column if not exists preferred_neighborhood_id uuid
  references public.neighborhoods(id) on delete set null;

-- A user may leave a room without deleting its local history.
alter table public.conversation_members
  add column if not exists left_at timestamptz,
  add column if not exists hidden_at timestamptz,
  add column if not exists role text not null default 'member';

-- Connect conversations to plans, faculties and communities without fake rooms.
alter table public.conversations
  add column if not exists source_type text,
  add column if not exists source_id uuid;

create unique index if not exists conversations_source_unique_idx
  on public.conversations (source_type, source_id)
  where source_type is not null and source_id is not null;

create table if not exists public.message_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  message_id uuid not null references public.messages(id) on delete cascade,
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  reason text not null default 'inappropriate',
  status public.report_status not null default 'open',
  created_at timestamptz not null default now(),
  unique (reporter_id, message_id)
);

create table if not exists public.plan_member_bans (
  plan_id uuid not null references public.plans(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  banned_by uuid not null references public.profiles(id) on delete cascade,
  reason text,
  created_at timestamptz not null default now(),
  primary key (plan_id, user_id)
);

create table if not exists public.campus_groups (
  id uuid primary key default gen_random_uuid(),
  university_id uuid not null references public.universities(id) on delete cascade,
  group_type text not null check (group_type in ('faculty', 'community')),
  name text not null,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (university_id, group_type, name)
);

create table if not exists public.campus_group_members (
  group_id uuid not null references public.campus_groups(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  joined_at timestamptz not null default now(),
  left_at timestamptz,
  primary key (group_id, user_id)
);

alter table public.message_reports enable row level security;
alter table public.plan_member_bans enable row level security;
alter table public.campus_groups enable row level security;
alter table public.campus_group_members enable row level security;

create policy "users create own message reports"
on public.message_reports for insert to authenticated
with check (
  reporter_id = auth.uid()
  and public.is_conversation_member(conversation_id)
);

create policy "users read own message reports"
on public.message_reports for select to authenticated
using (reporter_id = auth.uid());

create policy "plan owners manage plan bans"
on public.plan_member_bans for all to authenticated
using (
  exists (
    select 1 from public.plans
    where plans.id = plan_member_bans.plan_id
      and plans.owner_id = auth.uid()
  )
)
with check (
  banned_by = auth.uid()
  and exists (
    select 1 from public.plans
    where plans.id = plan_member_bans.plan_id
      and plans.owner_id = auth.uid()
  )
);

create policy "verified students read campus groups"
on public.campus_groups for select to authenticated
using (
  is_active
  and exists (
    select 1 from public.university_memberships membership
    where membership.university_id = campus_groups.university_id
      and membership.user_id = auth.uid()
      and membership.verification_status = 'verified'
  )
);

create policy "users manage own campus group membership"
on public.campus_group_members for all to authenticated
using (user_id = auth.uid())
with check (user_id = auth.uid());

commit;
