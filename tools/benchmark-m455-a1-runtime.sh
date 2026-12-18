#!/usr/bin/env bash

set -euo pipefail

: "${QWEN:?QWEN required}"
: "${SMOL:?SMOL required}"

test -f "$QWEN"
test -f "$SMOL"

root=benches/m455/a1/persistent

mkdir -p "$root"
rm -f "$root/summary.json"

a0=benches/m455/baseline/benchmark-persistent
a1=build/benchmark-persistent-a1

test -x "$a0"
test -x "$a1"

sha256sum "$a0" "$a1" > "$root/binaries.sha256"

run() {
    local name="$1"
    local model="$2"
    local mode="$3"
    local context="$4"
    local round="$5"
    local version="$6"

    local exe="$a0"

    if [[ "$version" == a1 ]]; then
        exe="$a1"
    fi

    local stem="$root/$name-c$context-r$round-$version"

    echo "=== $name C$context R$round $version ==="

    "$exe" +RTS -v -RTS \
        "$model" "$mode" "$context" 32 2 \
        2>&1 | tee "$stem.log"
}

workload() {
    local name="$1"
    local model="$2"
    local mode="$3"
    local context="$4"

    for round in 0 1 2 3; do
        if (( round % 2 == 0 )); then
            run "$name" "$model" "$mode" "$context" "$round" a0
            run "$name" "$model" "$mode" "$context" "$round" a1
        else
            run "$name" "$model" "$mode" "$context" "$round" a1
            run "$name" "$model" "$mode" "$context" "$round" a0
        fi
    done
}

# Primary workloads.
for context in 1 32 128 512 1024; do
    workload qwen-dual "$QWEN" dual "$context"
done

# Cross-mode and cross-model controls.
for context in 32 1024; do
    workload qwen-float "$QWEN" float "$context"
    workload smol-float "$SMOL" float "$context"
done

echo "M455 A1 RUNTIME RUN: PASS"
