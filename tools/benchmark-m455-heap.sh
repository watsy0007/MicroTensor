#!/usr/bin/env bash

set -euo pipefail

: "${QWEN:?QWEN is required}"
: "${SMOL:?SMOL is required}"

root=benches/m455/heap
mkdir -p "$root"

TIME_BIN="$(type -P time)"

if [[ -z "$TIME_BIN" ]]; then
    echo "GNU time not found" >&2
    exit 1
fi

run() {
    local name="$1"
    local model="$2"
    local mode="$3"
    local context="$4"
    local heap="$5"

    local stem="$root/$name-c$context-$heap"

    local rts=(-v)

    if [[ "$heap" != default ]]; then
        rts+=("-$heap")
    fi

    echo "=== $name context=$context heap=$heap ==="

    "$TIME_BIN" \
        -f 'peak_rss_kib=%M\nwall_s=%e\nuser_s=%U\nsystem_s=%S\nmajor_faults=%F\nminor_faults=%R' \
        -o "$stem.time" \
        ./build/benchmark-persistent \
        +RTS "${rts[@]}" -RTS \
        "$model" "$mode" "$context" 64 4 \
        2>&1 | tee "$stem.log"
}

# Alternate heap order between workloads to reduce
# systematic thermal and execution-order bias.

for heap in default H1M H5M H10M; do
    run qwen-dual "$QWEN" dual 32 "$heap"
done

for heap in H10M H5M H1M default; do
    run qwen-dual "$QWEN" dual 512 "$heap"
done

for heap in H5M default H10M H1M; do
    run qwen-float "$QWEN" float 32 "$heap"
done

for heap in H1M H10M default H5M; do
    run smol-float "$SMOL" float 32 "$heap"
done
