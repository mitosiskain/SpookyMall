#!/usr/bin/env bash
# Launches the Godot 4 Editor into the given scene (or editor_sandbox.tscn by default).
set -e
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GODOT_BIN="${GODOT_BIN:-$HOME/.local/bin/godot}"
if ! command -v "$GODOT_BIN" >/dev/null 2>&1; then
    GODOT_BIN="godot"
fi

if [ $# -eq 0 ]; then
    exec "$GODOT_BIN" --path "$DIR" --editor "res://scenes/sandbox/editor_sandbox.tscn"
else
    exec "$GODOT_BIN" --path "$DIR" --editor "$@"
fi
