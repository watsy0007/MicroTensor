#!/usr/bin/env bash

set -euo pipefail

: "${QWEN:?QWEN required}"
: "${SMOL:?SMOL required}"

root=benches/m455/attention/profile
mkdir -p "$root"

baseline=benches/m455/baseline/benchmark-persistent
profile=build/benchmark-attention-profile

run() {
    local name="$1"
    local model="$2"
    local mode="$3"
    local context="$4"

    local stem="$root/$name-c$context"

    echo "=== $name context=$context baseline ==="

    "$baseline" \
        "$model" "$mode" "$context" 16 2 \
        2>&1 | tee "$stem.base.log"

    echo "=== $name context=$context profile ==="

    "$profile" \
        "$model" "$mode" "$context" 16 2 \
        2>&1 | tee "$stem.profile.log"
}

for context in 1 32 128 512 1024; do
    run qwen-dual "$QWEN" dual "$context"
done

for context in 32 1024; do
    run qwen-float "$QWEN" float "$context"
    run smol-float "$SMOL" float "$context"
done
