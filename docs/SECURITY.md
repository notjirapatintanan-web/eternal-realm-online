# Security

## Phase 01
Single-player tool and test scene; no network, no accounts, no secrets. The Preview Studio reads files the developer picks; it never writes or uploads them.

## Keys (browser + Supabase)
- The Web client may contain only the Supabase URL and the **publishable** key; RLS protects all data.
- The Supabase **secret / service-role** key exists only in the game server's environment (`.env` on the host, never committed; template `.env.example`).
- CI runs `tools/ci/check_secrets.sh` and fails on committed `sb_secret_…` keys, service-role JWTs or `.env` files.
- RLS is enabled on every table; clients can't write progression (levels, EXP, items, gold): only the game server can, through transactional RPCs.

## Principles for later phases
- Never trust the client for damage, EXP, gold, inventory, cooldowns or position.
- Server-side validation + rate limits for every request; reject malformed/replayed packets (sequence numbers, session-bound tokens).
- Argon2id for passwords; secrets in environment variables / secret manager; never in git.
- Item/currency changes inside DB transactions with unique instance ids and audit logs.
- Anomaly detection (speed, teleport, duplication, bots) flags events for review — no automatic bans on a single signal.
- Game Master Studio only behind authentication + role-based access (Owner, Administrator, Game Master, Developer, Support, Read Only), every change audited (who, when, old, new), never exposed publicly.
