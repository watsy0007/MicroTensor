#!/usr/bin/env bash
set -eu
if [ "$#" -ne 2 ]; then echo 'usage: regression-m404.sh MODEL TOKENIZER' >&2; exit 2; fi
model=$1; tok=$2
out=${OUT_DIR:-benches/m404}
mkdir -p "$out"
run() { timeout -k 2s "${TEST_TIMEOUT:-30s}" "$@"; }
prompt='Once upon a time'
run ./build/generate-reference +RTS -H5M -v -RTS "$model" "$tok" "$prompt" 32 0 40 0.9 42 > "$out/reference.stdout" 2> "$out/reference.log"
python3 tools/extract-generate.py "$out/reference.stdout" > "$out/reference.text"
test -s "$out/reference.text"
for heap in 256K 512K 1M 5M; do
    echo "Generate H$heap"
    run ./build/generate +RTS -H"$heap" -v -RTS "$model" "$tok" "$prompt" 32 0 40 0.9 42 > "$out/H$heap-generate.stdout" 2> "$out/H$heap-generate.log"
    python3 tools/extract-generate.py "$out/H$heap-generate.stdout" > "$out/H$heap-generate.text"
    cmp "$out/reference.text" "$out/H$heap-generate.text"
done
for n in 1 16 64 128 256 512; do
    prompt=$(python3 -c "print('Once upon a time. ' * $n, end='')")
    echo "BPE repeat=$n bytes=${#prompt}"
    for trial in 1 2 3; do
        base="$out/P$n-$trial"
        run ./build/tokenizer-profile +RTS -H1M -v -RTS warm "$model" "$tok" "$prompt" 0 0 40 0.9 42 > "$base.stdout" 2> "$base.log"
        grep -q '^stage=finished ' "$base.log"
    done
done
python3 - "$out" <<'PY'
import pathlib,re,statistics,sys
root=pathlib.Path(sys.argv[1])
print('bytes trials cold_ms warm_ms')
for n in (1,16,64,128,256,512):
    cold=[]; warm=[]
    for i in (1,2,3):
        s=dict((k,float(v)) for k,v in re.findall(r'stage=(\w+) elapsed_s=([0-9.eE+-]+)',(root/f'P{n}-{i}.log').read_text()))
        assert s['load'] <= s['encode'] <= s['warm'] <= s['finished']
        cold.append(1000*(s['encode']-s['load'])); warm.append(1000*(s['warm']-s['encode']))
    print(n*18,3,f'{statistics.median(cold):.3f}',f'{statistics.median(warm):.3f}')
PY
echo 'M4.0.4 model regression OK'
