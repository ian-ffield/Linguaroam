#!/usr/bin/env bash
# Builds the Linux package with the bundled local model (0.9.87).
# Needs Godot 4.7.2 with its export templates, the llama.cpp Linux CPU build (extracted folder), and the llama3.2 GGUF file.
# Usage: tools/build_linux_package.sh <godot binary> <llama.cpp folder> <llama3.2 .gguf file>
set -euo pipefail
GODOT="$1"; LLAMA="$2"; MODEL="$3"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/build/linux"
mkdir -p "$OUT"
"$GODOT" --headless --path "$ROOT" --export-release "Linux" "$OUT/linguaroam.x86_64"
mkdir -p "$OUT/llm"
cp -r "$LLAMA"/. "$OUT/llm/"
cp "$MODEL" "$OUT/llm/llama3.2.gguf"
cp "$ROOT/licenses/NOTICE.txt" "$OUT/NOTICE.txt"
cp "$ROOT/licenses/NOTICE.txt" "$OUT/llm/NOTICE.txt"
cp "$ROOT/licenses/Llama-3.2-Community-License.txt" "$OUT/llm/"
cp "$ROOT/licenses/llama.cpp-LICENSE.txt" "$OUT/llm/"
echo "package folder: $OUT"
