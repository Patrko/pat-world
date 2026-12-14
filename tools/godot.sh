#!/usr/bin/env bash
# Runs the Godot console binary. Override with GODOT=/path/to/godot_console.exe
GODOT="${GODOT:-/d/downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe}"
exec "$GODOT" "$@"
