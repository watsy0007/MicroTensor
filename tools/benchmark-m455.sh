#!/usr/bin/env bash

set -euo pipefail

: "${QWEN:?QWEN is required}"
: "${SMOL:?SMOL is required}"

root=benches/m455/persistent
mkdir -p "$root"

run() {
    local name="$1"
    local model="$2"
    local mode="$3"
    local context="$4"

    echo "=== $name context=$context ==="

    ./build/benchmark-persistent \
        +RTS -v -RTS \
        "$model" "$mode" "$context" 32 4 \
        2>&1 | tee "$root/$name-c$context.log"
}

for context in 1 32 128 512 1024; do
    run qwen-float "$QWEN" float "$context"
    run qwen-dual "$QWEN" dual "$context"
    run smol-float "$SMOL" float "$context"
done
