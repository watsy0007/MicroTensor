#!/usr/bin/env bash
set -eu
if [ "$#" -ne 8 ]; then echo 'usage: profile-tokenizer.sh MODEL TOKENIZER PROMPT STEPS TEMP TOP_K TOP_P SEED' >&2; exit 2; fi
out=${OUT_DIR:-benches/m402b}
mkdir -p "$out"
for heap in ${HEAPS:-5M}; do
  for mode in startup weights load encode warm decoder prefill sample piece emit; do
    for trial in $(seq 1 "${TRIALS:-3}"); do
      base="$out/H${heap}-${mode}-${trial}"
      if ./build/tokenizer-profile-compact +RTS -H"$heap" -v -RTS "$mode" "$@" >"$base.stdout" 2>"$base.log"; then
        echo "$heap $mode $trial OK"
      else
        echo "$heap $mode $trial FAILED (see $base.log)" >&2
      fi
    done
  done
done
