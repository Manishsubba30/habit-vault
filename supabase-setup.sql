-- Habit Vault sync — run once in Supabase: SQL Editor → New query → paste → Run.
-- The database only ever stores encrypted vaults under a hashed name. It never sees a passcode,
-- a name, or any readable habit data. Nobody, including the project owner, can read a vault.
--
-- Access works like this: the app derives a separate "sync token" from the passcode on the device
-- (PBKDF2, 600,000 rounds). The database stores only a SHA-256 hash of that token and hands a vault
-- back only to someone who presents the matching token. The tables themselves are locked: the public
-- key can call the functions below and nothing else.
--
-- Friends (optional, off by default): someone who turns it on publishes a small score card under a
-- display name they choose. Only that card, friendships, cheers and challenge progress are stored in
-- readable form; the vault itself stays encrypted. Safe to run again after updates.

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

-- ================= Friends, challenges and cheers (optional) =================
-- Only what a person chooses to share lives here: display name and a small score card
-- (level, XP, weekly score, streak, badges, and the habits they pick). Money, gym numbers,
-- photos and notes stay inside the encrypted vault and never reach these tables.
-- Every call proves ownership with the same sync token as the vault itself.

create table if not exists public.hv_profiles (
  pid        text primary key check (pid ~ '^p[0-9a-f]{24}$'),
  vault_id   text not null unique references public.hv_vaults(id) on delete cascade,
  code       text not null unique check (code ~ '^[A-HJ-NP-Z2-9]{8}$'),
  name       text not null check (char_length(name) between 1 and 40),
  card       jsonb not null default '{}'::jsonb check (pg_column_size(card) <= 16384),
  updated_at timestamptz not null default now()
);
create table if not exists public.hv_friends (
  a          text not null references public.hv_profiles(pid) on delete cascade,
  b          text not null references public.hv_profiles(pid) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (a, b),
  check (a <> b)
);
create table if not exists public.hv_cheers (
  id         bigint generated always as identity primary key,
  from_pid   text not null references public.hv_profiles(pid) on delete cascade,
  to_pid     text not null references public.hv_profiles(pid) on delete cascade,
  emoji      text not null check (emoji in ('fire', 'clap', 'muscle', 'target', 'up')),
  day        date not null default ((now() at time zone 'utc')::date),
  created_at timestamptz not null default now(),
  unique (from_pid, to_pid, day)
);
create index if not exists hv_cheers_to on public.hv_cheers (to_pid, created_at desc);
create table if not exists public.hv_challenges (
  cid        text primary key check (cid ~ '^c[0-9a-f]{24}$'),
  owner      text references public.hv_profiles(pid) on delete set null,
  code       text not null unique check (code ~ '^[A-HJ-NP-Z2-9]{8}$'),
  title      text not null check (char_length(title) between 1 and 60),
  target     int  not null check (target between 1 and 366),
  starts     date not null,
  ends       date not null,
  created_at timestamptz not null default now(),
  check (ends >= starts and ends - starts <= 366)
);
create table if not exists public.hv_members (
  cid        text not null references public.hv_challenges(cid) on delete cascade,
  pid        text not null references public.hv_profiles(pid) on delete cascade,
  progress   int  not null default 0 check (progress between 0 and 366),
  joined_at  timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (cid, pid)
);

alter table public.hv_profiles   enable row level security;
alter table public.hv_friends    enable row level security;
alter table public.hv_cheers     enable row level security;
alter table public.hv_challenges enable row level security;
alter table public.hv_members    enable row level security;
revoke all on public.hv_profiles, public.hv_friends, public.hv_cheers, public.hv_challenges, public.hv_members from public, anon, authenticated;

-- internal helpers (not callable from the page)
create or replace function public.hv_code() returns text
language plpgsql volatile set search_path = '' as $$
declare a text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; b bytea := extensions.gen_random_bytes(8); r text := ''; i int;
begin
  for i in 0..7 loop r := r || substr(a, (get_byte(b, i) % 32) + 1, 1); end loop;
  return r;
end $$;
create or replace function public.hv_me(p_id text, p_token text) returns text
language plpgsql security definer set search_path = '' as $$
declare v text;
begin
  perform public.hv_auth(p_id, p_token);
  select pid into v from public.hv_profiles where vault_id = p_id;
  if v is null then raise exception 'noprofile'; end if;
  return v;
end $$;

-- create or update my public card, and report my challenge progress
create or replace function public.hv_social_put(p_id text, p_token text, p_name text, p_card jsonb, p_progress jsonb) returns json
language plpgsql security definer set search_path = '' as $$
declare v_pid text; v_code text; v_name text := left(btrim(coalesce(p_name, '')), 40); k text; n int;
begin
  perform public.hv_auth(p_id, p_token);
  if v_name = '' then raise exception 'name'; end if;
  if p_card is null or jsonb_typeof(p_card) <> 'object' then p_card := '{}'::jsonb; end if;
  select pid, code into v_pid, v_code from public.hv_profiles where vault_id = p_id;
  if v_pid is null then
    v_pid := 'p' || encode(extensions.gen_random_bytes(12), 'hex');
    loop
      v_code := public.hv_code();
      exit when not exists (select 1 from public.hv_profiles where code = v_code);
    end loop;
    insert into public.hv_profiles (pid, vault_id, code, name, card) values (v_pid, p_id, v_code, v_name, p_card);
  else
    update public.hv_profiles set name = v_name, card = p_card, updated_at = now() where pid = v_pid;
  end if;
  if p_progress is not null and jsonb_typeof(p_progress) = 'object' then
    for k, n in select key, least(366, greatest(0, coalesce((value #>> '{}')::numeric, 0)))::int from jsonb_each(p_progress) where jsonb_typeof(value) = 'number' loop
      update public.hv_members set progress = n, updated_at = now() where cid = k and pid = v_pid;
    end loop;
  end if;
  return json_build_object('pid', v_pid, 'code', v_code);
end $$;

-- everything the Friends tab shows
create or replace function public.hv_social_get(p_id text, p_token text) returns json
language plpgsql security definer set search_path = '' as $$
declare v_pid text; r json;
begin
  perform public.hv_auth(p_id, p_token);
  select pid into v_pid from public.hv_profiles where vault_id = p_id;
  if v_pid is null then return null; end if;
  select json_build_object(
    'me', (select json_build_object('pid', p.pid, 'code', p.code, 'name', p.name) from public.hv_profiles p where p.pid = v_pid),
    'friends', coalesce((select json_agg(json_build_object('pid', p.pid, 'name', p.name, 'card', p.card, 'updated', p.updated_at) order by p.name)
      from public.hv_friends f join public.hv_profiles p on p.pid = f.b where f.a = v_pid), '[]'::json),
    'cheers', coalesce((select json_agg(json_build_object('id', c.id, 'from', c.from_pid, 'name', p.name, 'emoji', c.emoji, 'at', c.created_at) order by c.created_at desc)
      from (select * from public.hv_cheers where to_pid = v_pid and created_at > now() - interval '14 days' order by created_at desc limit 50) c
      join public.hv_profiles p on p.pid = c.from_pid), '[]'::json),
    'sent', coalesce((select json_agg(json_build_object('to', c.to_pid, 'emoji', c.emoji))
      from public.hv_cheers c where c.from_pid = v_pid and c.day = (now() at time zone 'utc')::date), '[]'::json),
    'challenges', coalesce((select json_agg(json_build_object('cid', ch.cid, 'code', ch.code, 'title', ch.title, 'target', ch.target,
        'starts', ch.starts, 'ends', ch.ends, 'mine', ch.owner = v_pid,
        'members', (select json_agg(json_build_object('pid', p.pid, 'name', p.name, 'progress', m2.progress, 'level', p.card -> 'level') order by m2.progress desc, m2.joined_at)
          from public.hv_members m2 join public.hv_profiles p on p.pid = m2.pid where m2.cid = ch.cid)) order by ch.ends desc)
      from public.hv_members m join public.hv_challenges ch on ch.cid = m.cid where m.pid = v_pid), '[]'::json)
  ) into r;
  return r;
end $$;

create or replace function public.hv_friend_add(p_id text, p_token text, p_code text) returns json
language plpgsql security definer set search_path = '' as $$
declare v_pid text := public.hv_me(p_id, p_token); o_pid text; o_name text;
begin
  select pid, name into o_pid, o_name from public.hv_profiles where code = upper(btrim(coalesce(p_code, '')));
  if o_pid is null then raise exception 'nocode'; end if;
  if o_pid = v_pid then raise exception 'self'; end if;
  if (select count(*) from public.hv_friends where a = v_pid) >= 200 then raise exception 'limit'; end if;
  insert into public.hv_friends (a, b) values (v_pid, o_pid), (o_pid, v_pid) on conflict do nothing;
  return json_build_object('pid', o_pid, 'name', o_name);
end $$;

create or replace function public.hv_friend_del(p_id text, p_token text, p_pid text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_pid text := public.hv_me(p_id, p_token);
begin
  delete from public.hv_friends where (a = v_pid and b = p_pid) or (a = p_pid and b = v_pid);
end $$;

-- a new friend code; the old one stops working
create or replace function public.hv_code_new(p_id text, p_token text) returns text
language plpgsql security definer set search_path = '' as $$
declare v_pid text := public.hv_me(p_id, p_token); v_code text;
begin
  loop
    v_code := public.hv_code();
    exit when not exists (select 1 from public.hv_profiles where code = v_code) and not exists (select 1 from public.hv_challenges where code = v_code);
  end loop;
  update public.hv_profiles set code = v_code where pid = v_pid;
  return v_code;
end $$;

-- one cheer per person per day, only between friends or people in the same challenge
create or replace function public.hv_cheer(p_id text, p_token text, p_to text, p_emoji text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_pid text := public.hv_me(p_id, p_token);
begin
  if p_to = v_pid then raise exception 'self'; end if;
  if not exists (select 1 from public.hv_friends where a = v_pid and b = p_to)
     and not exists (select 1 from public.hv_members m1 join public.hv_members m2 on m1.cid = m2.cid where m1.pid = v_pid and m2.pid = p_to) then
    raise exception 'notfriend';
  end if;
  insert into public.hv_cheers (from_pid, to_pid, emoji) values (v_pid, p_to, p_emoji)
  on conflict (from_pid, to_pid, day) do update set emoji = excluded.emoji, created_at = now();
  delete from public.hv_cheers where created_at < now() - interval '30 days';
end $$;

create or replace function public.hv_challenge_new(p_id text, p_token text, p_title text, p_target int, p_starts date, p_ends date) returns json
language plpgsql security definer set search_path = '' as $$
declare v_pid text := public.hv_me(p_id, p_token); v_cid text := 'c' || encode(extensions.gen_random_bytes(12), 'hex'); v_code text;
begin
  delete from public.hv_challenges c where not exists (select 1 from public.hv_members m where m.cid = c.cid);
  if (select count(*) from public.hv_challenges where owner = v_pid and ends >= current_date - 30) >= 20 then raise exception 'limit'; end if;
  if p_target is null or p_starts is null or p_ends is null or p_ends < p_starts or p_ends - p_starts > 366 or p_target < 1 or p_target > p_ends - p_starts + 1 then raise exception 'bad'; end if;
  loop
    v_code := public.hv_code();
    exit when not exists (select 1 from public.hv_challenges where code = v_code) and not exists (select 1 from public.hv_profiles where code = v_code);
  end loop;
  insert into public.hv_challenges (cid, owner, code, title, target, starts, ends)
  values (v_cid, v_pid, v_code, left(btrim(coalesce(p_title, '')), 60), p_target, p_starts, p_ends);
  insert into public.hv_members (cid, pid) values (v_cid, v_pid);
  return json_build_object('cid', v_cid, 'code', v_code);
end $$;

create or replace function public.hv_challenge_join(p_id text, p_token text, p_code text) returns json
language plpgsql security definer set search_path = '' as $$
declare v_pid text := public.hv_me(p_id, p_token); v_cid text; v_title text;
begin
  select cid, title into v_cid, v_title from public.hv_challenges where code = upper(btrim(coalesce(p_code, '')));
  if v_cid is null then raise exception 'nocode'; end if;
  if not exists (select 1 from public.hv_members where cid = v_cid and pid = v_pid) then
    if (select count(*) from public.hv_members where cid = v_cid) >= 30 then raise exception 'full'; end if;
    if (select count(*) from public.hv_members where pid = v_pid) >= 30 then raise exception 'limit'; end if;
    insert into public.hv_members (cid, pid) values (v_cid, v_pid);
  end if;
  return json_build_object('cid', v_cid, 'title', v_title);
end $$;

create or replace function public.hv_challenge_leave(p_id text, p_token text, p_cid text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_pid text := public.hv_me(p_id, p_token);
begin
  delete from public.hv_members where cid = p_cid and pid = v_pid;
  if not exists (select 1 from public.hv_members where cid = p_cid) then delete from public.hv_challenges where cid = p_cid; end if;
end $$;

-- leave Friends completely: removes my card, friendships, cheers and challenge places
create or replace function public.hv_social_off(p_id text, p_token text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.hv_auth(p_id, p_token);
  delete from public.hv_profiles where vault_id = p_id;
  delete from public.hv_challenges c where not exists (select 1 from public.hv_members m where m.cid = c.cid);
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
  public.hv_photo_del(text, text, text),
  public.hv_social_put(text, text, text, jsonb, jsonb),
  public.hv_social_get(text, text),
  public.hv_friend_add(text, text, text),
  public.hv_friend_del(text, text, text),
  public.hv_code_new(text, text),
  public.hv_cheer(text, text, text, text),
  public.hv_challenge_new(text, text, text, int, date, date),
  public.hv_challenge_join(text, text, text),
  public.hv_challenge_leave(text, text, text),
  public.hv_social_off(text, text)
to anon, authenticated;
