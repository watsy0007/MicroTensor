#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
model=${1:-models/stories15M.bin}
tokenizer=${2:-models/tokenizer.bin}
out=${3:-benches/m38}
[[ -f "$model" && -f "$tokenizer" ]] || { echo 'usage: bash scripts/regression-m38.sh MODEL TOKENIZER [LOG_DIR]' >&2; exit 2; }
mkdir -p "$out"
flags=${KERNEL_FLAGS:--std=c99 -O3 -ffp-contract=off}
{ uname -a; ${CC:-cc} --version; git rev-parse HEAD; git status --short; sha256sum "$model" "$tokenizer"; echo "KERNEL_FLAGS=$flags"; } > "$out/environment.txt" 2>&1
# Force rebuild: make does not track changes to compiler flags.
build() { make -B -f Makefile.m3 KERNEL_FLAGS="$1" "${@:2}"; }
for t in tests/test-*-native.py; do python3 "$t"; done 2>&1 | tee "$out/native-tests.txt"
build "$flags" test-m1 test-m2 test-m3 generate 2>&1 | tee "$out/regression.txt"
generate_heap=${GENERATE_HEAP:-5M}
for temp in 0 0.7; do
    ./build/generate +RTS -H"$generate_heap" -v -RTS "$model" "$tokenizer" 'Once upon a time' 32 "$temp" 40 0.9 42 2>&1 | tee "$out/generate-$temp.txt"
done
for variant in on off; do
    extra=''; [[ $variant != off ]] || extra='-DMT_DISABLE_ATTENTION375'
    build "$flags $extra" benchmark-m365 benchmark-m366 benchmark-m367 2>&1 | tee "$out/build-$variant.txt"
    for exe in benchmark-m365 benchmark-m366 benchmark-m367; do cp "build/$exe" "$out/$exe-$variant"; done
done
# Alternate order across rounds to reduce systematic thermal/order bias.
for round in 1 2 3; do
    variants=(on off); [[ $round != 2 ]] || variants=(off on)
    for variant in "${variants[@]}"; do
        for p in 128 224; do
            for b in 1 16 32; do
                "$out/benchmark-m366-$variant" +RTS -H5M -v -RTS "$model" "$p" 32 3 "$b" 2>&1 | tee "$out/r${round}-${variant}-p${p}-b${b}.txt"
            done
        done
        "$out/benchmark-m365-$variant" +RTS -H5M -v -RTS 32 3 batch 2>&1 | tee "$out/r${round}-${variant}-attention.txt"
        "$out/benchmark-m367-$variant" +RTS -H5M -v -RTS "$model" 224 32 3 32 2>&1 | tee "$out/r${round}-${variant}-profile.txt"
    done
done
# Restore default build, then measure heap tradeoff.
build "$flags" benchmark-m366 2>&1 | tee "$out/build-restored.txt"
for heap in 1M 2M 5M; do
    ./build/benchmark-m366 +RTS -H"$heap" -v -RTS "$model" 224 32 3 32 2>&1 | tee "$out/heap-$heap.txt"
done
python3 tools/summarize-m38.py "$out" | tee "$out/summary.txt"
