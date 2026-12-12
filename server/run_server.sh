#!/usr/bin/env bash
# Starts the Eternal Realm zone server (headless) on this computer.
# Reads secrets from .env in the project root (never committed; see .env.example).
# Usage: server/run_server.sh            (GODOT=/path/to/godot to choose the binary)
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -f .env ]; then
  set -a; . ./.env; set +a
fi
GODOT_BIN="${GODOT:-godot}"
exec "$GODOT_BIN" --headless --path . res://server/zone_server.tscn
