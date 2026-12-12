-- W1 RLS / rules test. Runs in ONE transaction and rolls back (leaves no data).
-- Run with the Supabase MCP execute_sql or the SQL editor. Any failed check raises
-- an exception; the last line returns 'ALL W1 CHECKS PASSED'.
begin;

insert into auth.users (id, email, aud, role, raw_app_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', 'w1_test_a@example.invalid', 'authenticated', 'authenticated', '{}'),
  ('00000000-0000-0000-0000-0000000000b2', 'w1_test_b@example.invalid', 'authenticated', 'authenticated', '{}'),
  ('00000000-0000-0000-0000-0000000000c3', 'w1_test_srv@example.invalid', 'authenticated', 'authenticated', '{"role":"game_server"}');

create temp table t_ids (k text primary key, id uuid);
grant all on t_ids to authenticated;

-- ---------------------------------------------------------------- player A
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated","app_metadata":{}}', true);

insert into public.characters (slot, name) values (1, 'Aldren');
insert into public.characters (slot, name) values (2, 'นักรบไทย');
insert into t_ids select 'a1', id from public.characters where name = 'Aldren';

do $$
declare r record; c int;
begin
  select * into r from public.characters where name = 'Aldren';
  if r.level <> 1 or r.class_id <> 'cls_novice' or r.gold <> 0 or r.name_key <> 'aldren' then
    raise exception 'FAIL new character is not a level-1 novice: %', row_to_json(r);
  end if;
  -- client-chosen progression columns are not insertable
  begin
    insert into public.characters (slot, name, gold) values (3, 'RichGuy', 999999);
    raise exception 'FAIL insert with gold allowed';
  exception when insufficient_privilege then null;
  end;
  begin insert into public.characters (slot, name) values (3, 'ab'); raise exception 'FAIL short name';
  exception when raise_exception then if sqlerrm <> 'name_length' then raise; end if; end;
  begin insert into public.characters (slot, name) values (3, 'Seventeen_chars_x'); raise exception 'FAIL long name';
  exception when raise_exception then if sqlerrm not in ('name_length', 'name_characters') then raise; end if; end;
  begin insert into public.characters (slot, name) values (3, 'Bad Name'); raise exception 'FAIL space allowed';
  exception when raise_exception then if sqlerrm <> 'name_characters' then raise; end if; end;
  begin insert into public.characters (slot, name) values (3, 'xFuCkx'); raise exception 'FAIL profanity';
  exception when raise_exception then if sqlerrm <> 'name_not_allowed' then raise; end if; end;
  begin insert into public.characters (slot, name) values (3, 'TheAdmin'); raise exception 'FAIL reserved';
  exception when raise_exception then if sqlerrm <> 'name_not_allowed' then raise; end if; end;
  begin insert into public.characters (slot, name) values (3, 'ALDREN'); raise exception 'FAIL case-insensitive uniqueness';
  exception when unique_violation then null; end;
  begin insert into public.characters (slot, name) values (1, 'Other1'); raise exception 'FAIL slot reuse';
  exception when unique_violation then null; end;
  begin insert into public.characters (slot, name) values (4, 'Other2'); raise exception 'FAIL slot 4';
  exception when check_violation then null; end;
  insert into public.characters (slot, name) values (3, 'Third3');
  -- update by a player changes nothing (no policy)
  update public.characters set gold = 999999 where name = 'Aldren';
  get diagnostics c = row_count;
  if c <> 0 then raise exception 'FAIL player could update % rows', c; end if;
  select count(*) into c from public.characters;
  if c <> 3 then raise exception 'FAIL A sees % characters, expected 3', c; end if;
end $$;

-- ---------------------------------------------------------------- player B
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b2","role":"authenticated","app_metadata":{}}', true);
do $$
declare c int;
begin
  select count(*) into c from public.characters;
  if c <> 0 then raise exception 'FAIL B can see % of A''s characters', c; end if;
  delete from public.characters where name = 'Aldren';
  get diagnostics c = row_count;
  if c <> 0 then raise exception 'FAIL B deleted A''s character'; end if;
  begin insert into public.characters (slot, name) values (1, 'aldren'); raise exception 'FAIL name taken by another account';
  exception when unique_violation then null; end;
  -- B cannot insert for A (account_id is not insertable / is forced to auth.uid())
  begin
    insert into public.characters (account_id, slot, name) values ('00000000-0000-0000-0000-0000000000a1', 1, 'Sneaky');
    raise exception 'FAIL account_id insertable';
  exception when insufficient_privilege then null; end;
  -- B cannot register itself as a game server
  begin
    insert into public.game_servers (id, name, url) values ('evil', 'Evil', 'ws://evil');
    raise exception 'FAIL player registered a game server';
  exception when insufficient_privilege then null; end;
  select count(*) into c from public.game_servers;
end $$;

-- ---------------------------------------------------------------- anon
reset role;
set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
do $$
declare c int;
begin
  begin
    select count(*) into c from public.characters;
    raise exception 'FAIL anon can read characters';
  exception when insufficient_privilege then null; end;
  select count(*) into c from public.game_servers;   -- allowed (server list)
end $$;

-- ---------------------------------------------------------------- game server
reset role;
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000c3","role":"authenticated","app_metadata":{"role":"game_server"}}', true);
do $$
declare c int; v bigint; r record;
begin
  select count(*) into c from public.characters;
  if c < 3 then raise exception 'FAIL server sees % characters', c; end if;
  update public.characters set gold = 1234, level = 2, save = '{"character":{"level":2}}', online_until = now() + interval '1 minute', online_server = 'local1'
   where id = (select id from t_ids where k = 'a1');
  get diagnostics c = row_count;
  if c <> 1 then raise exception 'FAIL server update affected % rows', c; end if;
  begin
    update public.characters set name = 'Renamed' where id = (select id from t_ids where k = 'a1');
    raise exception 'FAIL name is updatable';
  exception when insufficient_privilege then null; end;
  select * into r from public.characters where id = (select id from t_ids where k = 'a1');
  if r.name <> 'Aldren' or r.gold <> 1234 or r.version < 3 then raise exception 'FAIL identity/version rules: %', row_to_json(r); end if;
  insert into public.game_servers (id, name, url, maps) values ('local1', 'Local test', 'ws://127.0.0.1:8765', '{map_greenwood_village}');
end $$;

-- ---------------------------------------------------------------- A again: online character cannot be deleted
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated","app_metadata":{}}', true);
do $$
declare c int;
begin
  delete from public.characters where id = (select id from t_ids where k = 'a1');
  get diagnostics c = row_count;
  if c <> 0 then raise exception 'FAIL deleted an online character'; end if;
  delete from public.characters where name = 'Third3';
  get diagnostics c = row_count;
  if c <> 1 then raise exception 'FAIL could not delete own offline character'; end if;
  begin
    perform private.make_game_server('w1_test_b@example.invalid');
    raise exception 'FAIL player could call make_game_server';
  exception when insufficient_privilege then null; end;
end $$;

reset role;
select 'ALL W1 CHECKS PASSED' as result;
rollback;
