#!/usr/bin/env bash
# Launches the Godot 4.7.2 Editor directly into Megamall Anomaly's main 3D map scene on Arch Linux.
set -e
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GODOT_BIN="${GODOT_BIN:-$HOME/.local/bin/godot}"
if ! command -v "$GODOT_BIN" >/dev/null 2>&1; then
    GODOT_BIN="godot"
fi
exec "$GODOT_BIN" --path "$DIR" --editor "res://scenes/main/megamall_main.tscn" "$@"
