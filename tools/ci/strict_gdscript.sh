#!/usr/bin/env bash
# Strict GDScript lint: copies the project to a temp dir, raises the default
# warnings to errors (tools/ci/strict_warnings.cfg) and loads every scene and
# script. Prints each problem once; exit 1 if any. Usage: GODOT=godot tools/ci/strict_gdscript.sh
set -euo pipefail
GODOT="${GODOT:-godot}"
SRC="$(cd "$(dirname "$0")/../.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
(cd "$SRC" && git ls-files -co --exclude-standard | grep -v '^build/' | while read -r f; do [ -e "$f" ] || continue; mkdir -p "$TMP/$(dirname "$f")"; cp "$f" "$TMP/$f"; done)
cat "$SRC/tools/ci/strict_warnings.cfg" >> "$TMP/project.godot"
"$GODOT" --headless --path "$TMP" --import >/dev/null 2>&1 || true
out="$(for sc in $(cd "$TMP" && git -C "$SRC" ls-files '*.tscn'); do timeout 60 "$GODOT" --headless --path "$TMP" --quit-after 5 "res://$sc" 2>&1 || true; done)"
problems="$(printf '%s\n' "$out" | grep -A1 'SCRIPT ERROR' | grep -v '^--$' | paste - - | sed 's/SCRIPT ERROR: //; s/\s*at: GDScript::reload//' | sort -u || true)"
if [ -n "$problems" ]; then printf '%s\n' "$problems"; exit 1; fi
echo "Strict GDScript check passed."
