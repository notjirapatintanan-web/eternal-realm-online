# Server Architecture (plan, not implemented)

> Superseded in detail by WEB_PLATFORM_PLAN.md §3–4 (browser client, Supabase, WebSocket/wss, Godot headless zone servers). Kept below as the original outline.

- **Authoritative server:** Godot 4 headless build reusing `shared/` (movement rules, combat formulas, state machine). The client sends intents; the server validates and broadcasts state.
- **Transport:** ENet (Godot high-level multiplayer) or WebSocket; fixed server tick (target 20 Hz), snapshot + delta, client interpolation (~100 ms), optional prediction for own movement.
- **Server validates:** movement speed/teleport, positions vs collision, attacks/skills/cooldowns, damage, EXP, level, inventory, equipment, loot, currency, trading, quest rewards, refinement, PvP.
- **Persistence:** PostgreSQL via a small DB service; transactions for every item/currency change; unique item instance ids; write-ahead of critical transactions to avoid dupes on crash/disconnect.
- **Accounts:** Argon2id password hashes, session tokens, duplicate-login protection, rate limiting.
- **Interest management:** per map instance, grid-based visibility.
- **First milestone:** two clients see and move around each other on the same map. No capacity claims without load tests.
- Secrets via environment variables; nothing in git.
