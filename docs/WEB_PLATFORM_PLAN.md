# Web Platform Plan — Browser-based MMORPG

Status: **proposal for owner approval** (2026-12-11). Analysis items are measured; plan items are not built yet unless marked ✅.

## 1. Target architecture (owner directive)
Godot 4.3 stable · GDScript · Compatibility renderer · Web/HTML5/WebGL 2 (single-thread export) · GitHub + GitHub Pages (dev/alpha hosting) · Supabase PostgreSQL + Supabase Auth · WebSocket · authoritative game server.

```
 Browser (GitHub Pages, https)                 Supabase (managed)
 ┌───────────────────────────┐   HTTPS/REST   ┌──────────────────────────┐
 │ Godot Web client (wasm)   │──────────────► │ Auth (GoTrue)            │
 │ - render, input, UI       │  publishable   │ PostgREST + RLS          │
 │ - Supabase Auth (login)   │  key only      │ Postgres (characters,    │
 │ - read own characters     │                │  items, skills, quests,  │
 │ - create/delete via RPC   │                │  ledger, logs)           │
 └─────────────┬─────────────┘                └───────────▲──────────────┘
               │ wss:// (JWT in hello)                    │ secret key (server env only)
               ▼                                          │ batched saves, transactions
 ┌──────────────────────────────────────────────────────────┴───┐
 │ Game server(s): Godot 4.3 headless (Linux), one per zone/map │
 │ - verifies JWT with Supabase, loads character                │
 │ - authoritative movement, combat, EXP, drops, currency       │
 │ - 20 Hz tick, snapshots + interest management                │
 │ - saves dirty state every 30–60 s / map change / logout      │
 └──────────────────────────────────────────────────────────────┘
```

Three separate deployables: `client/` (+ shared) → static web build; `server/` (+ shared) → headless Linux build; `database/` → SQL migrations. `shared/` holds the rules both use (movement limits, iso math, formulas, data loaders).

## 2. Compatibility audit of the existing project (measured)
Real Web export made in this session (Godot 4.3, `web_nothreads` template) and run in headless Chromium with WebGL 2 (SwiftShader).

| Area | Result | Action |
|---|---|---|
| Renderer | ✅ Compatibility = WebGL 2; boots, draws, shaders (placeholder ground) work | none |
| Single-thread export | ✅ `variant/thread_support=false`; no COOP/COEP headers needed → works on GitHub Pages | keep; never use `Thread` in client code |
| Boot | ✅ engine up in ~0.7 s from localhost (download time not included) | measure on Pages |
| Download size | index.wasm 35.4 MB (≈9 MB gzip, Pages compresses), index.pck 5.1 MB | later: custom template without 3D/unused modules |
| JSON data (`data/`, manifests) | ✅ exported via `include_filter="*.json"`, read with FileAccess | keep filter |
| `DirAccess` on `res://` | ✅ Studio lists characters inside the pck | none |
| Textures | ✅ imported + mipmapped, load in browser | see memory budget below |
| Studio file import (FileDialog) | ⚠️ no local file system in browsers | ✅ fixed: disabled on web with explanation (desktop-only tool) |
| Symbols (→ ✓ ✕ ◆ ◀ ▶) | ⚠️ rendered as boxes: no system-font fallback on web | ✅ fixed: ASCII in UI; only bundled fonts may be relied on |
| Thai text | ✅ bundled Noto Sans Thai; ⚠️ Thai typing in LineEdit (names/chat) on web not yet tested | test in auth/chat milestone |
| F1/F2/F3 shortcuts | ⚠️ browsers may take F-keys | ✅ fixed: 1/2/3 aliases |
| Click-to-move, WASD, camera, Y-sort | ✅ work in browser | none |
| Networking | ENet/UDP unavailable on web | WebSocket (wss) only |
| `_source/`, `concept/`, `reference/` | ✅ excluded (`.gdignore`), not shipped | none |
| Unit tests | ✅ 19/19 pass; run in CI before export | none |

### Memory budget (important for 8 directions)
A 512×512 RGBA frame is 1 MB in GPU memory. The full core set (368 frames) at master size = **≈368 MB for one character** — too much for a browser tab. Plan:
- Keep 512 masters (not exported) for art review; generate **game frames at 256×256** (spec section 07 allows it; the game draws the Novice at 0.36 ≈ 184 px tall, so 256 loses nothing visible).
- Trim transparent space and pack per-animation **texture atlases** (the Novice fills ~45% of the canvas width).
- Use VRAM compression for desktop browsers (S3TC/BPTC) where quality allows.
- Estimate: 368 frames × 256² trimmed ≈ 40–50 MB uncompressed, ~10–15 MB compressed per character type; other players share the same textures.
A build-time atlas tool (`tools/atlas/`) is part of the next milestone.

## 3. Supabase design (to implement after approval)
### Keys
- **Client:** project URL + **publishable key** (`sb_publishable_…`, safe to ship; RLS protects data). Put in at build time from GitHub Actions *variables* into `client/config/supabase_public.json`.
- **Game server:** **secret key** (`sb_secret_…`) from an environment variable / host secret store only. Never in the repo, never in the client. CI runs a secret-pattern check (✅ added).

### Tables (first migration)
| Table | Purpose | Client access (RLS) |
|---|---|---|
| `profiles` (id = auth.users.id) | account profile, role, ban state | select/update own non-privileged columns |
| `characters` | name (unique, case-insensitive), slot, gender, appearance jsonb, class, base/job level+exp, stat points, STR…LUK, HP/MP, map_id, pos_x/pos_y, gold, version, soft-delete | **select own only**; create/delete only through RPC |
| `item_instances` (uuid) | every item: template id, owner character, location (inventory/equipment/storage), slot, qty, refine, cards, bound | select own |
| `character_skills` | skill id + level | select own |
| `character_quests` | quest id, state, progress jsonb | select own |
| `currency_ledger` | every gold change with reason (audit / anti-dup) | none |
| `game_servers` | zone server URL, maps, heartbeat, load | select (to find a server) |
| `character_sessions` | which server holds a character (lease) → duplicate-login guard | none |
| `name_blocklist`, `game_logs`, `admin_logs` | moderation & audit | none |

Rules: RLS **enabled on every table**; clients never insert/update progression rows. `create_character(name, gender, appearance)` and `delete_character(id)` are `security definer` RPCs that check ownership, slot limit (e.g. 3), name format/blocklist/uniqueness and always create a Level-1 Novice. All progression writes come from the game server through `save_character_state(jsonb)` in one transaction with optimistic `version` checks.
Content definitions (items, monsters, skills, EXP tables) stay as versioned JSON in `data/` shared by client and server; the Game Master Studio may move them into DB tables later.

### Not every frame
Positions live in server memory. Saved to the DB only: every 30–60 s if changed, on map change, logout, disconnect, and server shutdown. Item/currency changes are saved immediately in transactions.

## 4. Game server design
- Godot 4.3 **headless Linux** export (`dedicated_server` preset), reusing `shared/` code.
- Transport: `TCPServer` + `WebSocketPeer` with a **custom versioned message protocol** (JSON first, binary later), not Godot high-level RPC. That keeps client and server scene trees independent and lets a zone server be rewritten later without touching the client.
- Flow: client logs in with Supabase → gets JWT → reads `game_servers` → connects `wss://zone…` → `hello{jwt, character_id, protocol}` → server verifies the JWT with Supabase Auth, checks ownership, takes the `character_sessions` lease, loads state → `welcome{snapshot}`.
- Client sends **intents** only (`move_to`, `attack`, `pickup`, `chat`, `use_item`); the server validates speed, collision, range, cooldowns and computes damage/EXP/drops/gold.
- 20 Hz simulation, 10–20 Hz snapshots, area-of-interest grid, client interpolation (~100 ms), prediction only for own movement.
- Rate limits per connection, message size limits, sequence numbers, kick on malformed traffic.
- **TLS:** GitHub Pages is https, so browsers only allow `wss://`. The server runs behind TLS (Caddy/nginx with Let's Encrypt, or a host with built-in TLS).
- **Scaling path:** one process per zone (map group); `game_servers` registry + heartbeat; portals hand the player over (save → lease transfer → reconnect). Later: gateway/matchmaker, more regions. The client is a static site and can move from GitHub Pages to Cloudflare Pages/Netlify/S3 without code changes (server URLs come from the registry, the Supabase URL from config).

## 5. Revised roadmap (proposed)
Original Phase 02 (offline core gameplay) is replaced by an online-first order so nothing has to be rewritten for the server later.

| Milestone | Content | Done when |
|---|---|---|
| **W0 Web foundation** ✅ | Web export preset (single-thread), web fixes, CI build/test/deploy to Pages, browser smoke test, this plan | export loads in Chromium with 0 errors (done locally; Pages needs the GitHub repo) |
| **W1 Accounts & characters** | Supabase project, migrations + RLS + RLS tests, `create/delete_character` RPCs, Godot Supabase client (HTTPRequest), register/login/logout/session refresh, character create (Novice) / select / delete with confirmation, Thai input test, atlas tool (256 px game frames) | a new player can register on the Pages URL, create, list and delete characters; RLS tests prove another account can't read/write them |
| **W2 Multiplayer foundation** | headless server, protocol v1, JWT verification, leases, zone with collision, server-authoritative movement, snapshots + interpolation, chat, periodic save (position/map), reconnect, server deploy with wss | two browsers on different machines log in, see each other move and chat; position persists after relog |
| **W3 Core gameplay (server-side)** | monster (1 type) AI, normal attack, HP/MP, damage, EXP/level, drops, pickup, inventory + basic equipment persisted, gold ledger | kill → EXP/drop → relog keeps everything; client cannot forge damage/gold (tests) |
| W4+ | classes/stats/skills, economy, world, social, endgame, GM Studio (as in DEVELOPMENT_ROADMAP.md) | per phase |

The Web export is rebuilt and smoke-tested in CI on every push, plus a manual browser check at the end of each milestone.

## 6. Decisions needed from the owner
1. **Approve** this architecture and the online-first roadmap (W1 → W2 → W3).
2. **GitHub repository:** name/owner to push to (Pages needs it, and the repo must be public or on a plan that has Pages for private repos).
3. **Supabase project:** create it yourself (free tier, region `ap-southeast-1` Singapore recommended for Thailand), or authorize me to create it through the Supabase connector.
4. **Game server hosting (costs money or setup time):** e.g. a small VPS (Hetzner/DigitalOcean/Oracle Free Tier) with Caddy for TLS, or Fly.io. Development can run locally until W2's deploy step.
5. **Character slots per account** (proposed 3) and **name rules** (proposed 3–16 chars, Thai/English letters and digits, unique ignoring case).

### Owner answers (2026-12-12)
| # | Decision |
|---|---|
| 2 | GitHub: `notjirapatintanan-web/eternal-realm-online` (branch `main`), connected and pushed 2026-12-12 |
| 3 | Supabase: **(ข)** Claude creates the project through the Supabase connector (free tier, Singapore) — when Phase 03 starts |
| 4 | Game server: **(ก)** run locally/in the dev container first (free; 2-player tests; not reachable from outside). Paid hosting needs a later approval |
| 5 | 3 characters per account; names 3–16 characters, Thai/English letters and digits, unique ignoring case, profanity filtered (server-side) |
Phase 03 itself still starts only with the owner's go-ahead (phase gate).

### Implementation notes (Phase 03, 2026-12-12)
- **Deviation (§3 Keys):** the game server does **not** use the Supabase secret key. It signs in as a dedicated Auth account with `app_metadata.role = game_server`; RLS grants that role exactly what the server needs. Reason: no all-powerful key on any machine, rotation in the dashboard, smaller blast radius. Details: SERVER_ARCHITECTURE.md.
- Tables actually created: `characters` (save jsonb with versioning, lease columns) and `game_servers`; `private.banned_words`. Item instances/ledger tables are later work (Phase 05); items live in the character save with unique uids for now.
- Supabase project: `fswxnwnrrilfwafbeaxc` (free plan, Singapore), created via the connector. Game server runs locally (owner answer 4 ก).
