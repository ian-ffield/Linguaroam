#!/bin/sh
# Starts LinguaRoam with the lightweight OpenGL renderer.
# Use this in a virtual machine or on older/integrated graphics.
# Usage:  ./run_fast.sh /path/to/Godot_v4.x-stable_linux.x86_64
GODOT="${1:-godot}"
exec "$GODOT" --path "$(dirname "$0")" --rendering-method gl_compatibility
