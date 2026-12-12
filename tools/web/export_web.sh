#!/usr/bin/env bash
# Export the Web build locally. Usage: GODOT=/path/to/godot tools/web/export_web.sh
# Needs the Godot 4.3 export templates (Editor -> Manage Export Templates).
set -euo pipefail
GODOT="${GODOT:-godot}"
cd "$(dirname "$0")/../.."
# build/ lives inside the project: keep Godot from importing its own output.
mkdir -p build && touch build/.gdignore
"$GODOT" --headless --path . --import
mkdir -p build/web
"$GODOT" --headless --path . --export-release "Web" build/web/index.html
touch build/web/.nojekyll
cp tools/web/launchers/* build/web/
echo "Exported to build/web. Serve with: python3 tools/web/serve.py"
