#!/usr/bin/env bash
set -euo pipefail
TIME_BIN=$(type -P time) || { echo "GNU time not found" >&2; exit 1; }
model=${1:?usage: bench-m4121.sh MODEL [TRIALS]}
trials=${2:-3}
out=benches/m4121c
mkdir -p "$out"
for ((i=1;i<=trials;i++)); do
  for mode in reference fixed buffered native; do
    stem="$out/$mode-$i"
    "$TIME_BIN" -v ./build/inspect-gguf +RTS -H1M -v -RTS --reader "$mode" "$model" > "$stem.out" 2> "$stem.stats"
    sed '/^tensor_info_offset=/q' "$stem.out" > "$stem.metadata"
    if [[ "$mode" != reference ]]; then
      diff -u "$out/reference-$i.metadata" "$stem.metadata"
    fi
  done
done
for f in "$out"/*.stats; do
  echo "=== $f ==="
  grep -E 'Elapsed|Maximum resident' "$f"
  grep -E 'cells allocated|max cells used|foreign alloc| GCs|total expired time|gc expired time' "${f%.stats}.out"
done
