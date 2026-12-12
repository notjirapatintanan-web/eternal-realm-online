# Security

## Phase 01
Single-player tool and test scene; no network, no accounts, no secrets. The Preview Studio reads files the developer picks; it never writes or uploads them.

## Keys (browser + Supabase)
- The Web client may contain only the Supabase URL and the **publishable** key; RLS protects all data.
- The Supabase **secret / service-role** key exists only in the game server's environment (`.env` on the host, never committed; template `.env.example`).
- CI runs `tools/ci/check_secrets.sh` and fails on committed `sb_secret_…` keys, service-role JWTs or `.env` files.
- RLS is enabled on every table; clients can't write progression (levels, EXP, items, gold): only the game server can, through transactional RPCs.

## Phase 03 — implemented (2026-12-12)
- **Passwords:** Supabase Auth stores only salted **bcrypt** hashes (the master prompt says "such as Argon2id"; Supabase Auth does not offer Argon2id — bcrypt is an accepted password hash; no password is ever stored or logged by the game). The client never saves the password; "remember me" keeps only the refresh token in `user://` / browser storage.
- **No secret key anywhere:** the zone server signs in as its own Auth user with `app_metadata.role = "game_server"` (set only by SQL `private.make_game_server(email)`); RLS checks `private.is_game_server()`. Its e-mail/password live only in `.env` on the server machine (git-ignored, `.env.example` is the template, export excludes `server/*`).
- **RLS on every table:** players can select only their own characters; create/delete go through trigger-checked inserts/deletes (3 slots, name rules, banned words `private.banned_words`, unique `name_key`); players cannot update characters (no client-written progress). `game_servers` is readable by signed-in users, writable only by the server role. Tested by `supabase/tests/w1_rls_test.sql` and `test_online_accounts_p03` (live).
- **Server authority:** the client sends intents only; commands are whitelisted with typed arguments (`WorldSim.COMMANDS`), all results (movement, damage, EXP, drops, gold, shop, teleport) are computed by the server.
- **Duplicate login / item duplication guard:** one lease per character (`online_until`, `online_server`, 90 s), atomic claim; saves only while holding the lease.
- **Abuse limits:** token buckets (commands 30/s, chat 0.5/s), 4 KB message cap, hello timeout 10 s, idle 45 s, kicked after 300 dropped commands, chat length 160 and control characters stripped, chat shown as escaped text (no BBCode injection).
- **Owner action:** Supabase Security Advisor warns *leaked password protection is disabled* (Dashboard → Authentication → Settings; needs a paid plan on some tiers). INFO `rls_enabled_no_policy` on `private.banned_words` is intentional (not exposed).
- **Not yet:** wss/TLS (needed before anyone outside can connect), e-mail confirmation/SMTP policy, account bans, audit tables, anomaly detection.

## Principles for later phases
- Never trust the client for damage, EXP, gold, inventory, cooldowns or position.
- Server-side validation + rate limits for every request; reject malformed/replayed packets (sequence numbers, session-bound tokens).
- Argon2id for passwords; secrets in environment variables / secret manager; never in git.
- Item/currency changes inside DB transactions with unique instance ids and audit logs.
- Anomaly detection (speed, teleport, duplication, bots) flags events for review — no automatic bans on a single signal.
- Game Master Studio only behind authentication + role-based access (Owner, Administrator, Game Master, Developer, Support, Read Only), every change audited (who, when, old, new), never exposed publicly.
