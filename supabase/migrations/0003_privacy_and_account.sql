begin;

create table if not exists public.privacy_settings (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  allow_discovery boolean not null default true,
  show_distance boolean not null default true,
  show_online boolean not null default true,
  anonymous_mode boolean not null default false,
  updated_at timestamptz not null default now()
);

alter table public.privacy_settings enable row level security;

create policy "users manage own privacy settings"
on public.privacy_settings for all to authenticated
using (user_id = auth.uid())
with check (user_id = auth.uid());

create or replace function public.is_plan_participant(target_plan_id uuid)
returns boolean
language sql
stable
security definer set search_path = public
as $$
  select exists (
    select 1
    from public.plan_members
    where plan_id = target_plan_id
      and user_id = auth.uid()
      and status in ('requested', 'approved', 'joined')
  ) or exists (
    select 1
    from public.plans
    where id = target_plan_id
      and owner_id = auth.uid()
  );
$$;

create policy "plan participants can view member list"
on public.plan_members for select to authenticated
using (public.is_plan_participant(plan_id));

commit;
