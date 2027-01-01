#!/usr/bin/env bash
# Builds the Linux package. The game ships no language model: the talk is rule-based.
# Needs Godot 4.7.2 with its export templates.
# Usage: tools/build_linux_package.sh <godot binary>
set -euo pipefail
GODOT="$1"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/build/linux"
mkdir -p "$OUT"
"$GODOT" --headless --path "$ROOT" --export-release "Linux" "$OUT/linguaroam.x86_64"
echo "package folder: $OUT"
