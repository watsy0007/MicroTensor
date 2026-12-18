#!/usr/bin/env bash

set -euo pipefail

: "${QWEN:?QWEN is required}"
: "${SMOL:?SMOL is required}"

root=benches/m454/memcheck
mkdir -p "$root"

run() {
    local name="$1"
    local model="$2"
    local mode="$3"

    echo "=== $name ==="

    valgrind \
        --tool=memcheck \
        --leak-check=full \
        --show-leak-kinds=all \
        --errors-for-leak-kinds=definite,indirect \
        --track-fds=yes \
        --num-callers=24 \
        --error-exitcode=99 \
        --log-file="$root/$name.memcheck.log" \
        ./build/validate-lifecycle "$model" "$mode" \
        2>&1 | tee "$root/$name.run.log"
}

run smol-float "$SMOL" float
run qwen-float "$QWEN" float
run qwen-dual "$QWEN" dual
