#!/bin/bash
# Eternal Realm Online - local web test. Double-click to start, close this window to stop.
cd "$(dirname "$0")"
PORT=8060
if ! command -v python3 >/dev/null 2>&1; then
  echo "Python 3 is not installed. Install it from https://www.python.org/downloads/ and double-click again."
  read -r -p "Press Enter to close"
  exit 1
fi
(sleep 1; xdg-open "http://localhost:$PORT/index.html") &
echo "Serving on http://localhost:$PORT  (close this window to stop)"
python3 -m http.server "$PORT" --bind 127.0.0.1
