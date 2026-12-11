#!/usr/bin/env python3
"""Serve build/web on http://localhost:8060 with the MIME type the Godot web build needs.
Single-thread export: no COOP/COEP headers are required (same as GitHub Pages)."""
import functools
import http.server
from pathlib import Path

root = Path(__file__).resolve().parents[2] / "build" / "web"
handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=str(root))
handler.func.extensions_map[".wasm"] = "application/wasm"
print(f"Serving {root} at http://localhost:8060")
http.server.ThreadingHTTPServer(("127.0.0.1", 8060), handler).serve_forever()
