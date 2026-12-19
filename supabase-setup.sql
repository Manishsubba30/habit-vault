-- Habit Vault sync — run once in Supabase: SQL Editor → New query → paste → Run.
-- The database only ever stores encrypted vaults under a hashed name. It never sees a passcode,
-- a name, or any readable habit data. Nobody, including the project owner, can read a vault.
--
-- Access works like this: the app derives a separate "sync token" from the passcode on the device
-- (PBKDF2, 600,000 rounds). The database stores only a SHA-256 hash of that token and hands a vault
-- back only to someone who presents the matching token. The tables themselves are locked: the public
-- key can call the functions below and nothing else.

create extension if not exists pgcrypto with schema extensions;

create table if not exists public.hv_vaults (
  id          text primary key check (id ~ '^u[0-9a-f]{24}$'),
  auth_hash   text not null,
  rev         bigint not null default 1,
  data        text not null check (length(data) <= 4000000),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table if not exists public.hv_photos (
  vault_id    text not null references public.hv_vaults(id) on delete cascade,
  photo_id    text not null check (photo_id ~ '^[0-9a-f]{16}$'),
  data        text not null check (length(data) <= 4000000),
  updated_at  timestamptz not null default now(),
  primary key (vault_id, photo_id)
);

alter table public.hv_vaults enable row level security;
alter table public.hv_photos enable row level security;
-- No policies on purpose: the tables can't be read or written directly, only through the functions below.
revoke all on public.hv_vaults from anon, authenticated;
revoke all on public.hv_photos from anon, authenticated;

create or replace function public.hv_hash(p_token text) returns text
language sql immutable set search_path = '' as $$
  select encode(extensions.digest(p_token, 'sha256'), 'hex');
$$;

create or replace function public.hv_auth(p_id text, p_token text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if p_token is null or length(p_token) <> 64 or not exists (
    select 1 from public.hv_vaults v where v.id = p_id and v.auth_hash = public.hv_hash(p_token)
  ) then
    raise exception 'auth';
  end if;
end $$;

-- Is a name taken? (Only answers yes/no for a hashed name.)
create or replace function public.hv_exists(p_id text) returns boolean
language sql security definer set search_path = '' stable as $$
  select exists(select 1 from public.hv_vaults v where v.id = p_id);
$$;

-- Fetch your encrypted vault.
create or replace function public.hv_get(p_id text, p_token text) returns json
language plpgsql security definer set search_path = '' as $$
declare r public.hv_vaults;
begin
  perform public.hv_auth(p_id, p_token);
  select * into r from public.hv_vaults where id = p_id;
  return json_build_object('rev', r.rev, 'data', r.data, 'updated_at', r.updated_at);
end $$;

-- Save your encrypted vault. p_base = the version you started from (0 to create a new vault).
-- Refuses with 'conflict' if another device saved in between, and 'exists' if the name is taken.
create or replace function public.hv_put(p_id text, p_token text, p_data text, p_base bigint) returns bigint
language plpgsql security definer set search_path = '' as $$
declare cur bigint;
begin
  if p_base = 0 then
    if p_token is null or length(p_token) <> 64 then raise exception 'auth'; end if;
    insert into public.hv_vaults(id, auth_hash, rev, data) values (p_id, public.hv_hash(p_token), 1, p_data)
      on conflict (id) do nothing;
    if found then return 1; end if;
    raise exception 'exists';
  end if;
  perform public.hv_auth(p_id, p_token);
  select rev into cur from public.hv_vaults where id = p_id for update;
  if cur <> p_base then raise exception 'conflict'; end if;
  update public.hv_vaults set data = p_data, rev = cur + 1, updated_at = now() where id = p_id;
  return cur + 1;
end $$;

-- Change passcode: swap the sync token and save the vault re-encrypted with the new passcode.
create or replace function public.hv_rekey(p_id text, p_token text, p_new_token text, p_data text) returns bigint
language plpgsql security definer set search_path = '' as $$
declare cur bigint;
begin
  perform public.hv_auth(p_id, p_token);
  if p_new_token is null or length(p_new_token) <> 64 then raise exception 'auth'; end if;
  select rev into cur from public.hv_vaults where id = p_id for update;
  update public.hv_vaults set auth_hash = public.hv_hash(p_new_token), data = p_data, rev = cur + 1, updated_at = now() where id = p_id;
  return cur + 1;
end $$;

-- Delete your vault and all its photos.
create or replace function public.hv_delete(p_id text, p_token text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.hv_auth(p_id, p_token);
  delete from public.hv_vaults where id = p_id;
end $$;

-- Encrypted progress photos.
create or replace function public.hv_photo_put(p_id text, p_token text, p_photo text, p_data text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.hv_auth(p_id, p_token);
  insert into public.hv_photos(vault_id, photo_id, data) values (p_id, p_photo, p_data)
    on conflict (vault_id, photo_id) do update set data = excluded.data, updated_at = now();
end $$;

create or replace function public.hv_photo_get(p_id text, p_token text, p_photo text) returns text
language plpgsql security definer set search_path = '' as $$
begin
  perform public.hv_auth(p_id, p_token);
  return (select data from public.hv_photos where vault_id = p_id and photo_id = p_photo);
end $$;

create or replace function public.hv_photo_list(p_id text, p_token text) returns json
language plpgsql security definer set search_path = '' as $$
begin
  perform public.hv_auth(p_id, p_token);
  return coalesce((select json_agg(photo_id) from public.hv_photos where vault_id = p_id), '[]'::json);
end $$;

create or replace function public.hv_photo_del(p_id text, p_token text, p_photo text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.hv_auth(p_id, p_token);
  delete from public.hv_photos where vault_id = p_id and photo_id = p_photo;
end $$;

-- Only the public-facing functions can be called with the publishable key.
revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on function
  public.hv_exists(text),
  public.hv_get(text, text),
  public.hv_put(text, text, text, bigint),
  public.hv_rekey(text, text, text, text),
  public.hv_delete(text, text),
  public.hv_photo_put(text, text, text, text),
  public.hv_photo_get(text, text, text),
  public.hv_photo_list(text, text),
  public.hv_photo_del(text, text, text)
to anon, authenticated;
