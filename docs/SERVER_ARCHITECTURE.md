# Server Architecture (Phase 03 — implemented)

Three separate parts (owner directive, WEB_PLATFORM_PLAN.md):

```
Browser (Godot Web export)            Zone server (Godot headless)             Supabase
 client/  — draws, sends intents  ⇄  server/ + shared/sim (all rules)    ⇄  Auth + PostgreSQL (RLS)
   │  WebSocket JSON (ws:// local,       one WorldSim per map ("zone")          characters.save (jsonb),
   │  wss:// behind TLS later)           30 Hz ticks, 15 Hz snapshots           leases, game_servers
   └── Supabase REST (publishable key + player JWT): sign up / in, list / create / delete characters
```

## Who decides what
| Decision | Where |
|---|---|
| Movement, collision, speed, portals | zone server (`WorldSim`, client only sends intents: move-to, keyboard direction, run) |
| Hit / miss / crit / damage, cooldowns, monster AI | zone server |
| EXP, level, gold, drops, pickup, shop, teleport, inventory, equipment | zone server |
| Character name rules, 3 slots, ownership | database (trigger + RLS); client only pre-checks for instant feedback |
| Saving | zone server → database every 30 s, on map change and on logout / disconnect (never per frame) |
| Animation timing, floating numbers, sounds | client (display only, never approves anything) |

## Processes and files
- `server/zone_server.tscn` → `zone_server_main.gd` (reads env) → `ZoneServer` (`server/zone_server.gd`).
- `ZoneServer`: `TCPServer` + `WebSocketPeer.accept_stream` (browser-compatible, no ENet/UDP); sessions (`ZoneSession`) with hello timeout, idle timeout, token-bucket rate limits, 4 KB message cap; zones = `WorldSim.open_zone(map)` for every map.
- `ZoneBackend` interface; `SupabaseZoneBackend` (real), `tests/support/MemoryZoneBackend` (tests).
- Client: `Online` autoload (`client/net/online.gd`) holds `SupabaseClient` (`shared/net/supabase_client.gd`), `NetClient` (WebSocket + auto-reconnect) and `NetSim` (a read-only mirror of the zone with the same query API as `WorldSim`, so `GameScene` and the HUD are unchanged).
- Tunables: `data/config/server.json` (port, rates, timeouts, limits). Secrets: environment only (`.env`, git-ignored; `.env.example`).

## Multi-player WorldSim
`WorldSim` stays the single-player simulation (offline mode is unchanged and still tested). `open_zone(map)` switches it to zone mode: `players` = pid → `PlayerCtx` (entity, character, inventory, cooldowns). Before running a command or a tick step for a player the sim switches the "current player" (`_use(pid)`), so every Phase 02 rule runs unchanged per player. Monsters aggro the nearest valid player; personal events (EXP, gold, inventory, dialogue …) carry `to: pid`, zone events (attack, damage, death, loot …) go to everyone on the map. Portal / teleport / respawn to another map = **transfer**: the player leaves the zone with their save data and the server adds them to the destination zone (new welcome to the client, save written immediately).

## Login and duplicate-login protection
1. Client signs in with Supabase Auth (e-mail + password) → JWT.
2. Lobby lists the account's characters (RLS: own rows only) and online servers (`game_servers`, heartbeat < 2 min, plus `fallback_servers` in `data/config/online.json`).
3. `hello {protocol, token, character_id}` → server verifies the token with `GET /auth/v1/user`, loads the row (server role), checks the owner.
4. **Lease:** atomic `PATCH … where online_until is null or expired or online_server = me` → `online_until = now + 90 s`. A character can be online on one server only. On the same server a second login replaces the first (the first window is told "logged in from another window").
5. Saves only succeed while the server holds the lease (`online_server = me`), so a server that lost the lease can never overwrite newer progress.
6. Logout / disconnect: final save + lease released. Crash: lease expires after 90 s; progress since the last save (≤ 30 s) is lost.

## Server identity without a secret key (deviation from WEB_PLATFORM_PLAN §3, recorded 2026-12-12)
The plan said the server would hold the Supabase secret key. Implemented instead: the server signs in as its **own Auth account** whose `app_metadata.role = "game_server"` (set by the owner with `select private.make_game_server('email')`). RLS policies (`private.is_game_server()`) let only that role write saves, leases and `game_servers`. Why: no all-powerful key exists anywhere outside the Supabase dashboard; a leaked server password can only do what the server role is allowed to (no schema changes, no auth admin), and it can be rotated in the dashboard. `app_metadata` cannot be edited by users.

## Protocol v1 (JSON text frames, `NetCodec`)
Vector2 = `{"_v":[x,y]}`; integral numbers come back as int.

Client → server: `hello {protocol, token, character_id}` · `cmd {name, args, seq}` (names/arg types: `WorldSim.COMMANDS`; anything else rejected) · `chat {text}` (≤ 160 chars, control chars stripped) · `ping {c}` · `bye`.

Server → client: `welcome {pid, map, time, tick_rate, snapshot_rate, entities, loot, rows, me}` (also on every zone change) · `snap {time, rows, new?, gone?}` with rows `[id, x, y, vx, vy, facing(0–7), hp, max_hp, flags(1 alive, 2 running)]` (NPCs are sent once, not every snapshot) · `ev {list}` (WorldSim events) · `me {me}` (private state: character, level, hp/mp, inventory) · `res {seq, ok:false, error}` (refused intent) · `chat {ch, from, text}` · `pong` · `error {code}` then close.

Client interpolation: render time = server time − 2 snapshots (~140 ms); events are released when the picture reaches their time, so the attack animation and the damage number line up with the positions on screen.

## Limits (data/config/server.json)
30 commands/s (burst 60, kick after 300 dropped), chat 1 per 2 s (burst 3), hello within 10 s, idle 45 s (client pings every 5 s), max 50 players per server process. **No capacity claim:** tested with 2 players (live) and 3 sessions (automated). Load tests are Phase 11/12 work.

## Running it
See README → "Online (Phase 03)". Local: `server/run_server.sh` (Linux/macOS) or `START_SERVER_WINDOWS.bat` in the server package. Production later: put the process behind a TLS reverse proxy (wss://), set `ER_PUBLIC_URL`, one process per zone group (`ER_SERVER_ID`), each registers itself in `game_servers`.
