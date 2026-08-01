begin;

create extension if not exists pg_cron with schema extensions;

create table if not exists public.maintenance_runs (
  id bigint generated always as identity primary key,
  job_name text not null,
  started_at timestamptz not null default now(),
  finished_at timestamptz,
  affected_rows integer not null default 0,
  status text not null default 'running'
    check (status in ('running', 'succeeded', 'failed')),
  error_message text
);

alter table public.maintenance_runs enable row level security;
revoke all on table public.maintenance_runs from anon, authenticated;

create or replace function public.run_maintenance_jobs()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  run_id bigint;
  changed integer := 0;
  step_count integer := 0;
begin
  insert into public.maintenance_runs(job_name)
  values ('routine_cleanup') returning id into run_id;

  update public.single_search_queue
  set status = 'cancelled', updated_at = now()
  where status in ('waiting', 'matched') and expires_at <= now();
  get diagnostics step_count = row_count; changed := changed + step_count;

  update public.duo_search_queue
  set status = 'cancelled', updated_at = now()
  where status in ('waiting', 'matched', 'ready') and expires_at <= now();
  get diagnostics step_count = row_count; changed := changed + step_count;

  update public.matches
  set status = 'cancelled'
  where status = 'pending' and expires_at is not null and expires_at <= now();
  get diagnostics step_count = row_count; changed := changed + step_count;

  update public.call_sessions
  set status = 'missed', ended_at = coalesce(ended_at, now())
  where status in ('creating', 'ringing', 'connecting')
    and created_at <= now() - interval '2 minutes';
  get diagnostics step_count = row_count; changed := changed + step_count;

  update public.duo_invites
  set status = 'expired'
  where status = 'pending' and expires_at <= now();
  get diagnostics step_count = row_count; changed := changed + step_count;

  update public.friend_invites
  set status = 'expired'
  where status = 'pending' and expires_at <= now();
  get diagnostics step_count = row_count; changed := changed + step_count;

  delete from public.external_auth_sessions
  where expires_at < now() or consumed_at < now() - interval '1 day';
  get diagnostics step_count = row_count; changed := changed + step_count;

  delete from public.device_tokens
  where last_seen_at < now() - interval '90 days';
  get diagnostics step_count = row_count; changed := changed + step_count;

  delete from public.account_sessions
  where coalesce(revoked_at, last_seen_at) < now() - interval '90 days';
  get diagnostics step_count = row_count; changed := changed + step_count;

  delete from public.notifications
  where created_at < now() - interval '180 days';
  get diagnostics step_count = row_count; changed := changed + step_count;

  update public.maintenance_runs
  set finished_at = now(), affected_rows = changed, status = 'succeeded'
  where id = run_id;

  return jsonb_build_object('status', 'succeeded', 'affected_rows', changed);
exception when others then
  update public.maintenance_runs
  set finished_at = now(), affected_rows = changed, status = 'failed',
      error_message = left(sqlerrm, 1000)
  where id = run_id;
  raise;
end;
$$;

revoke all on function public.run_maintenance_jobs() from public;
grant execute on function public.run_maintenance_jobs() to service_role;

create or replace function public.get_system_health()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'database', 'ok',
    'checked_at', now(),
    'last_maintenance_at',
      (select max(finished_at) from public.maintenance_runs
       where job_name = 'routine_cleanup' and status = 'succeeded'),
    'stale_single_searches',
      (select count(*) from public.single_search_queue
       where status in ('waiting','matched') and expires_at <= now()),
    'stale_duo_searches',
      (select count(*) from public.duo_search_queue
       where status in ('waiting','matched','ready') and expires_at <= now()),
    'stale_calls',
      (select count(*) from public.call_sessions
       where status in ('creating','ringing','connecting')
         and created_at <= now() - interval '2 minutes')
  );
$$;

revoke all on function public.get_system_health() from public;
grant execute on function public.get_system_health() to service_role;

do $$
declare existing_job bigint;
begin
  select jobid into existing_job from cron.job
  where jobname = 'ortam-routine-cleanup' limit 1;
  if existing_job is not null then perform cron.unschedule(existing_job); end if;
  perform cron.schedule(
    'ortam-routine-cleanup',
    '*/5 * * * *',
    'select public.run_maintenance_jobs();'
  );
end;
$$;

commit;
