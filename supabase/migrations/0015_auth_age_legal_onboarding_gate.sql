-- Server-authoritative registration, age, legal consent and onboarding gate.
create extension if not exists citext;

alter table public.profiles
  add column if not exists username citext,
  add column if not exists account_status text not null default 'active',
  add column if not exists suspension_reason text,
  add column if not exists suspended_until timestamptz;

alter table public.profiles drop constraint if exists profiles_account_status_check;
alter table public.profiles add constraint profiles_account_status_check check (
  account_status in ('active', 'suspended', 'banned', 'deletion_pending')
);
alter table public.profiles drop constraint if exists profiles_username_check;
alter table public.profiles add constraint profiles_username_check check (
  username is null or username::text ~ '^[a-z0-9_]{3,24}$'
);
create unique index if not exists profiles_username_unique
on public.profiles (lower(username::text)) where username is not null;

create table if not exists public.legal_documents (
  document_type text not null check (document_type in ('terms', 'privacy')),
  version text not null,
  title text not null,
  body_markdown text not null,
  effective_at timestamptz not null,
  is_current boolean not null default false,
  primary key (document_type, version)
);
create unique index if not exists legal_documents_one_current
on public.legal_documents (document_type) where is_current;

insert into public.legal_documents (
  document_type, version, title, body_markdown, effective_at, is_current
) values
  ('terms', '2026-08-01', 'ORTAM Kullanım Koşulları',
   'ORTAM yalnızca 18 yaş ve üzeri kullanıcılar içindir. Kullanıcılar güvenlik, topluluk ve içerik kurallarına uymayı kabul eder.',
   '2026-08-01T00:00:00Z', true),
  ('privacy', '2026-08-01', 'ORTAM Gizlilik ve KVKK Aydınlatma Metni',
   'ORTAM hesap, profil, konum, eşleşme ve isteğe bağlı dış servis verilerini yalnız açıklanan amaçlar ve kullanıcı tercihleri kapsamında işler.',
   '2026-08-01T00:00:00Z', true)
on conflict (document_type, version) do update
set title = excluded.title, body_markdown = excluded.body_markdown,
    effective_at = excluded.effective_at, is_current = excluded.is_current;

alter table public.legal_documents enable row level security;
create policy legal_documents_authenticated_read on public.legal_documents
for select to authenticated using (true);

create table if not exists public.user_legal_acceptances (
  user_id uuid not null references public.profiles(id) on delete cascade,
  document_type text not null,
  document_version text not null,
  accepted_at timestamptz not null default now(),
  acceptance_source text not null default 'registration',
  primary key (user_id, document_type, document_version),
  foreign key (document_type, document_version)
    references public.legal_documents(document_type, version)
);
alter table public.user_legal_acceptances enable row level security;
create policy user_legal_acceptances_own_read
on public.user_legal_acceptances for select to authenticated
using (user_id = auth.uid());

create table if not exists public.account_appeals (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  reason text not null check (char_length(reason) between 20 and 2000),
  status text not null default 'submitted' check (
    status in ('submitted', 'reviewing', 'accepted', 'rejected')
  ),
  created_at timestamptz not null default now(),
  resolved_at timestamptz
);
alter table public.account_appeals enable row level security;
create policy account_appeals_own_read on public.account_appeals
for select to authenticated using (user_id = auth.uid());

create or replace function public.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  supplied_birth_date date;
  supplied_username text;
  terms_version text;
  privacy_version text;
begin
  supplied_birth_date := nullif(new.raw_user_meta_data ->> 'birth_date', '')::date;
  supplied_username := lower(nullif(btrim(new.raw_user_meta_data ->> 'username'), ''));
  terms_version := nullif(new.raw_user_meta_data ->> 'terms_version', '');
  privacy_version := nullif(new.raw_user_meta_data ->> 'privacy_version', '');
  if (supplied_birth_date is null or supplied_username is null)
      and coalesce(new.raw_app_meta_data ->> 'provider', 'email') <> 'email' then
    insert into public.profiles (id, display_name, onboarding_completed)
    values (new.id, coalesce(new.raw_user_meta_data ->> 'full_name',
      new.raw_user_meta_data ->> 'name', ''), false)
    on conflict (id) do nothing;
    return new;
  end if;
  if supplied_birth_date is null or supplied_birth_date > current_date - interval '18 years' then
    raise exception 'minimum_age_18_required';
  end if;
  if supplied_username is null or supplied_username !~ '^[a-z0-9_]{3,24}$' then
    raise exception 'invalid_username';
  end if;
  if not exists (select 1 from public.legal_documents where document_type = 'terms' and version = terms_version and is_current)
     or not exists (select 1 from public.legal_documents where document_type = 'privacy' and version = privacy_version and is_current) then
    raise exception 'current_legal_acceptance_required';
  end if;

  insert into public.profiles (
    id, display_name, username, birth_date, age, onboarding_completed
  ) values (
    new.id, coalesce(new.raw_user_meta_data ->> 'display_name', ''),
    supplied_username, supplied_birth_date,
    extract(year from age(current_date, supplied_birth_date))::smallint, false
  ) on conflict (id) do update set
    username = excluded.username, birth_date = excluded.birth_date,
    age = excluded.age, updated_at = now();
  insert into public.user_legal_acceptances (
    user_id, document_type, document_version, acceptance_source
  ) values
    (new.id, 'terms', terms_version, 'registration'),
    (new.id, 'privacy', privacy_version, 'registration');
  return new;
end;
$$;

-- The original trigger name is retained; replacing its target function keeps
-- existing deployments migration-safe.
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
for each row execute function public.handle_new_auth_user();

create or replace function public.protect_profile_authority_columns()
returns trigger language plpgsql set search_path = public as $$
begin
  if current_user = 'authenticated' then
    if new.birth_date is distinct from old.birth_date
       or new.age is distinct from old.age
       or new.onboarding_completed is distinct from old.onboarding_completed
       or new.is_suspended is distinct from old.is_suspended
       or new.account_status is distinct from old.account_status
       or new.suspension_reason is distinct from old.suspension_reason
       or new.suspended_until is distinct from old.suspended_until
       or new.username is distinct from old.username then
      raise exception 'protected_profile_field';
    end if;
  end if;
  return new;
end;
$$;
drop trigger if exists protect_profile_authority_columns on public.profiles;
create trigger protect_profile_authority_columns before update on public.profiles
for each row execute function public.protect_profile_authority_columns();

create or replace function public.complete_my_onboarding(
  new_bio text,
  new_interests text[],
  new_avatar_url text,
  new_purpose text,
  new_neighborhood_slug text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare neighborhood public.neighborhoods%rowtype;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  if not exists (select 1 from auth.users where id = auth.uid() and email_confirmed_at is not null) then
    raise exception 'email_confirmation_required';
  end if;
  if char_length(btrim(coalesce(new_bio, ''))) < 10 then raise exception 'bio_required'; end if;
  if coalesce(array_length(new_interests, 1), 0) < 2 then raise exception 'minimum_two_interests'; end if;
  if nullif(btrim(new_avatar_url), '') is null then raise exception 'avatar_required'; end if;
  if nullif(btrim(new_purpose), '') is null then raise exception 'purpose_required'; end if;
  select * into neighborhood from public.neighborhoods
  where slug = new_neighborhood_slug and is_active limit 1;
  if neighborhood.id is null then raise exception 'valid_neighborhood_required'; end if;
  if exists (select 1 from public.profiles where id = auth.uid() and (is_suspended or account_status <> 'active')) then
    raise exception 'account_not_active';
  end if;

  update public.profiles set bio = btrim(new_bio), interests = new_interests,
    avatar_url = new_avatar_url, city = neighborhood.city,
    district = neighborhood.district, onboarding_completed = true,
    updated_at = now() where id = auth.uid();
  insert into public.discovery_preferences (
    user_id, mode, purpose, min_age, max_age, max_distance_km,
    verified_only, preferred_neighborhood_id, updated_at
  ) values (
    auth.uid(), 'single', btrim(new_purpose), 18, 28, 8, true,
    neighborhood.id, now()
  ) on conflict (user_id) do update set
    purpose = excluded.purpose,
    preferred_neighborhood_id = excluded.preferred_neighborhood_id,
    updated_at = now();
end;
$$;
revoke all on function public.complete_my_onboarding(text, text[], text, text, text) from public;
grant execute on function public.complete_my_onboarding(text, text[], text, text, text) to authenticated;

create or replace function public.complete_my_oauth_registration(
  new_username text,
  new_birth_date date,
  terms_version text,
  privacy_version text
)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  new_username := lower(btrim(new_username));
  if new_username !~ '^[a-z0-9_]{3,24}$' then raise exception 'invalid_username'; end if;
  if new_birth_date is null or new_birth_date > current_date - interval '18 years' then
    raise exception 'minimum_age_18_required';
  end if;
  if not exists (select 1 from public.legal_documents where document_type = 'terms' and version = terms_version and is_current)
     or not exists (select 1 from public.legal_documents where document_type = 'privacy' and version = privacy_version and is_current) then
    raise exception 'current_legal_acceptance_required';
  end if;
  update public.profiles set username = new_username, birth_date = new_birth_date,
    age = extract(year from age(current_date, new_birth_date))::smallint,
    updated_at = now() where id = auth.uid();
  insert into public.user_legal_acceptances(user_id, document_type, document_version, acceptance_source)
  values
    (auth.uid(), 'terms', terms_version, 'oauth_completion'),
    (auth.uid(), 'privacy', privacy_version, 'oauth_completion')
  on conflict do nothing;
end;
$$;
revoke all on function public.complete_my_oauth_registration(text, date, text, text) from public;
grant execute on function public.complete_my_oauth_registration(text, date, text, text) to authenticated;

create or replace function public.get_my_account_gate()
returns table (
  email_confirmed boolean,
  identity_complete boolean,
  onboarding_completed boolean,
  account_status text,
  suspension_reason text,
  suspended_until timestamptz,
  legal_current boolean
)
language sql stable security definer set search_path = public as $$
  select auth_user.email_confirmed_at is not null,
    profile.username is not null and profile.birth_date is not null
      and profile.birth_date <= current_date - interval '18 years',
    profile.onboarding_completed, profile.account_status,
    profile.suspension_reason, profile.suspended_until,
    (select count(*) = 2 from public.legal_documents document
      where document.is_current and exists (
        select 1 from public.user_legal_acceptances acceptance
        where acceptance.user_id = auth.uid()
          and acceptance.document_type = document.document_type
          and acceptance.document_version = document.version
      ))
  from auth.users auth_user join public.profiles profile on profile.id = auth_user.id
  where auth_user.id = auth.uid();
$$;
revoke all on function public.get_my_account_gate() from public;
grant execute on function public.get_my_account_gate() to authenticated;

create or replace function public.submit_my_account_appeal(appeal_reason text)
returns uuid language plpgsql security definer set search_path = public as $$
declare appeal_id uuid;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  if char_length(btrim(coalesce(appeal_reason, ''))) not between 20 and 2000 then
    raise exception 'invalid_appeal_reason';
  end if;
  if not exists (select 1 from public.profiles where id = auth.uid() and account_status in ('suspended', 'banned')) then
    raise exception 'account_not_restricted';
  end if;
  insert into public.account_appeals(user_id, reason)
  values (auth.uid(), btrim(appeal_reason)) returning id into appeal_id;
  return appeal_id;
end;
$$;
revoke all on function public.submit_my_account_appeal(text) from public;
grant execute on function public.submit_my_account_appeal(text) to authenticated;
