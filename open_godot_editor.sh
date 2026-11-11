#!/usr/bin/env bash
# Launches the Godot 4 Editor (reopens your last active Editor tabs, or opens a specific res:// scene if passed).
set -e
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GODOT_BIN="${GODOT_BIN:-$HOME/.local/bin/godot}"
if ! command -v "$GODOT_BIN" >/dev/null 2>&1; then
    GODOT_BIN="godot"
fi

exec "$GODOT_BIN" --path "$DIR" --editor "$@"
