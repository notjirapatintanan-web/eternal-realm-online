# Security

## Phase 01
Single-player tool and test scene; no network, no accounts, no secrets. The Preview Studio reads files the developer picks; it never writes or uploads them.

## Principles for later phases
- Never trust the client for damage, EXP, gold, inventory, cooldowns or position.
- Server-side validation + rate limits for every request; reject malformed/replayed packets (sequence numbers, session-bound tokens).
- Argon2id for passwords; secrets in environment variables / secret manager; never in git.
- Item/currency changes inside DB transactions with unique instance ids and audit logs.
- Anomaly detection (speed, teleport, duplication, bots) flags events for review — no automatic bans on a single signal.
- Game Master Studio only behind authentication + role-based access (Owner, Administrator, Game Master, Developer, Support, Read Only), every change audited (who, when, old, new), never exposed publicly.
