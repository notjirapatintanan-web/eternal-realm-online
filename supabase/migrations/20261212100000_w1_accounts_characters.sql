-- Eternal Realm Online — W1: accounts & characters (Phase 03)
-- Accounts are Supabase Auth users (passwords hashed by Supabase Auth, never stored here).
-- Clients (publishable key + user JWT) may only: list their own characters, create a
-- Level-1 Novice in a free slot (name rules enforced here), delete an offline character.
-- All progression writes come from the authoritative game server, which signs in as a
-- dedicated Auth account whose app_metadata.role = 'game_server' (app_metadata is not
-- user-editable). No service-role / secret key is needed anywhere.

create schema if not exists private;
revoke all on schema private from public, anon;
grant usage on schema private to authenticated;

-- ------------------------------------------------------------------ helpers
create or replace function private.is_game_server()
returns boolean
language sql stable
set search_path = ''
as $$
  select coalesce((auth.jwt() -> 'app_metadata' ->> 'role') = 'game_server', false);
$$;
revoke all on function private.is_game_server() from public, anon;
grant execute on function private.is_game_server() to authenticated;

-- Words not allowed inside character names (moderation; not readable by clients).
create table private.banned_words (
  word text primary key check (word = lower(word) and char_length(word) between 2 and 32)
);
alter table private.banned_words enable row level security;
revoke all on private.banned_words from public, anon, authenticated;

-- ------------------------------------------------------------------ characters
create table public.characters (
  id uuid primary key default gen_random_uuid(),
  account_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  slot smallint not null check (slot between 1 and 3),
  name text not null,
  name_key text not null,
  gender text not null default 'male' check (gender in ('male', 'female')),
  class_id text not null default 'cls_novice',
  level integer not null default 1 check (level between 1 and 99),
  gold bigint not null default 0 check (gold between 0 and 2000000000),
  map_id text not null default '',
  -- full authoritative save written by the game server (WorldSim.to_save()); the server
  -- re-validates it on load, it is never trusted blindly
  save jsonb not null default '{}'::jsonb,
  version bigint not null default 1,
  online_until timestamptz,            -- lease held by a game server (duplicate-login guard)
  online_server text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  last_login_at timestamptz,
  constraint characters_account_slot_uq unique (account_id, slot),
  constraint characters_name_key_uq unique (name_key)
);
create index characters_account_idx on public.characters (account_id);
alter table public.characters enable row level security;

revoke all on public.characters from public, anon, authenticated;
grant select on public.characters to authenticated;
grant insert (slot, name, gender) on public.characters to authenticated;   -- players: only these
grant delete on public.characters to authenticated;
grant update (level, gold, map_id, class_id, save, online_until, online_server, last_login_at) on public.characters to authenticated; -- RLS: game server only

create policy characters_select_own on public.characters
  for select to authenticated
  using (account_id = (select auth.uid()) or (select private.is_game_server()));

create policy characters_insert_own on public.characters
  for insert to authenticated
  with check (account_id = (select auth.uid()));

create policy characters_delete_own_offline on public.characters
  for delete to authenticated
  using (account_id = (select auth.uid()) and (online_until is null or online_until < now()));

create policy characters_update_server on public.characters
  for update to authenticated
  using ((select private.is_game_server()))
  with check ((select private.is_game_server()));

-- Name rules (owner decision 2026-12-12): 3–16 characters, Thai / English letters and
-- digits only, unique ignoring case, banned words filtered. 3 characters per account.
create or replace function private.characters_before_insert()
returns trigger
language plpgsql
security definer          -- reads private.banned_words; trigger only, not callable via the API
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  n text := btrim(new.name);
begin
  if uid is null then
    raise exception 'not_signed_in' using errcode = 'P0001';
  end if;
  new.account_id := uid;
  if char_length(n) < 3 or char_length(n) > 16 then
    raise exception 'name_length' using errcode = 'P0001';
  end if;
  if n !~ '^[A-Za-z0-9ก-๙]+$' then
    raise exception 'name_characters' using errcode = 'P0001';
  end if;
  if exists (select 1 from private.banned_words b where position(b.word in lower(n)) > 0) then
    raise exception 'name_not_allowed' using errcode = 'P0001';
  end if;
  if (select count(*) from public.characters c where c.account_id = uid) >= 3 then
    raise exception 'slot_limit' using errcode = 'P0001';
  end if;
  new.name := n;
  new.name_key := lower(n);
  -- everything else is a fresh Level-1 Novice, whatever the request contained
  new.class_id := 'cls_novice';
  new.level := 1;
  new.gold := 0;
  new.map_id := '';
  new.save := '{}'::jsonb;
  new.version := 1;
  new.online_until := null;
  new.online_server := null;
  new.created_at := now();
  new.updated_at := now();
  return new;
end;
$$;
revoke all on function private.characters_before_insert() from public, anon, authenticated;

create trigger characters_before_insert
  before insert on public.characters
  for each row execute function private.characters_before_insert();

create or replace function private.characters_before_update()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  -- identity columns never change after creation
  new.id := old.id;
  new.account_id := old.account_id;
  new.slot := old.slot;
  new.name := old.name;
  new.name_key := old.name_key;
  new.created_at := old.created_at;
  new.version := old.version + 1;
  new.updated_at := now();
  return new;
end;
$$;
revoke all on function private.characters_before_update() from public, anon, authenticated;

create trigger characters_before_update
  before update on public.characters
  for each row execute function private.characters_before_update();

-- ------------------------------------------------------------------ game servers registry
create table public.game_servers (
  id text primary key check (id ~ '^[a-z0-9_-]{2,40}$'),
  name text not null,
  url text not null,                     -- ws://… (local dev) / wss://… (production)
  region text not null default 'local',
  maps text[] not null default '{}',
  status text not null default 'online' check (status in ('online', 'offline', 'maintenance')),
  players integer not null default 0,
  max_players integer not null default 50,
  heartbeat_at timestamptz not null default now()
);
alter table public.game_servers enable row level security;
revoke all on public.game_servers from public, anon, authenticated;
grant select on public.game_servers to anon, authenticated;
grant insert, update on public.game_servers to authenticated;

create policy game_servers_read on public.game_servers
  for select to anon, authenticated using (true);
create policy game_servers_insert_server on public.game_servers
  for insert to authenticated with check ((select private.is_game_server()));
create policy game_servers_update_server on public.game_servers
  for update to authenticated
  using ((select private.is_game_server()))
  with check ((select private.is_game_server()));

-- ------------------------------------------------------------------ owner helper
-- Run in the SQL editor (as the project owner) after creating the server's Auth account:
--   select private.make_game_server('server-email@example.com');
create or replace function private.make_game_server(p_email text)
returns uuid
language plpgsql
set search_path = ''
as $$
declare uid uuid;
begin
  update auth.users
     set raw_app_meta_data = coalesce(raw_app_meta_data, '{}'::jsonb) || '{"role": "game_server"}'::jsonb
   where email = lower(p_email)
  returning id into uid;
  if uid is null then
    raise exception 'no auth user with that email';
  end if;
  return uid;
end;
$$;
revoke all on function private.make_game_server(text) from public, anon, authenticated;
