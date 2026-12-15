#!/usr/bin/env bash
set -eu
model=${1:-models/stories15M.bin}
mkdir -p build/m30
for heap in default 50M 20M 10M 5M; do
    flags=()
    if [[ $heap != default ]]; then flags=(+RTS "-H$heap" -v -RTS); fi
    for exe in baseline-runtime runtime-stages benchmark-forward; do
        args=()
        case $exe in runtime-stages) args=("$model");; benchmark-forward) args=("$model" 8 32 3);; esac
        out=build/m30/$exe-$heap
        if timeout 180 "./build/$exe" "${flags[@]}" "${args[@]}" > "$out.txt" 2> "$out.stderr"; then status=0; else status=$?; fi
        printf '%s %s exit=%s\n' "$exe" "$heap" "$status" | tee "$out.status"
    done
done
