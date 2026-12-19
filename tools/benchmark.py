import json
import os
import subprocess
import argparse
import math
import re
from pathlib import Path
from statistics import median

parser = argparse.ArgumentParser()
parser.add_argument('--out', type=Path, default=Path('benches/runtime/benchmark'))
parser.add_argument('--summarize-only', action='store_true')
args = parser.parse_args()
root = args.out
root.mkdir(parents=True, exist_ok=True)
out = root / "summary.json"
out.unlink(missing_ok=True)

modes = ["qwen-float", "qwen-dual", "smol-float"]
contexts = [1, 32, 128, 512, 1024]

if not args.summarize_only:
    for context in contexts:
        for name in modes:
            model, mode = name.split('-')
            path = os.environ[model.upper()]
            with (root / f'{name}-c{context}.log').open('w') as log:
                print(f'{name} context={context}', flush=True)
                subprocess.run(['./build/benchmark-persistent', '+RTS', '-v', '-RTS', path, mode, str(context), '32', '4'], stdout=log, stderr=subprocess.STDOUT, check=True)
    with (root / 'benchmark.log').open('w') as log:
        for context in contexts:
            for name in modes:
                log.write(f'=== {name} context={context} ===\n')
                log.write((root / f'{name}-c{context}.log').read_text())

fixed_keys = [
    "load_ms",
    "session_init_ms",
    "cold_ttfl_ms",
    "session_close_ms",
    "mapping_close_ms",
]

trial_keys = [
    "reset_ms",
    "warm_ttfl_ms",
    "prefill_ms",
    "decode_ms",
    "prefill_tok_s",
    "decode_tok_s",
]

def parse(path):
    text = path.read_text()
    lines = text.splitlines()

    assert "M455 PERSISTENT BENCHMARK: PASS" in lines, path

    def values(key):
        return [
            float(line.split("=", 1)[1])
            for line in lines
            if line.startswith(key + "=")
        ]

    def one(key):
        v = values(key)
        assert len(v) == 1, (path, key, v)
        return v[0]

    assert values("trial") == [0, 1, 2, 3]

    result = {
        "context": int(one("context")),
        "decode_count": int(one("decode_count")),
        "capacity": int(one("capacity")),
    }

    for key in fixed_keys:
        result[key] = one(key)
        assert math.isfinite(result[key])
        assert result[key] >= 0

    for key in trial_keys:
        v = values(key)
        assert len(v) == 4, (path, key)
        assert all(math.isfinite(x) and x >= 0 for x in v)

        measured = v[1:]

        result[key] = median(measured)
        result[key + "_min"] = min(measured)
        result[key + "_max"] = max(measured)
        result[key + "_trials"] = measured

    def rts_int(pattern):
        m = re.search(pattern, text)
        return int(m[1].replace(",", "")) if m else None

    result["rts"] = {
        "cells_allocated": rts_int(
            r"([\d,]+)\s+cells allocated"
        ),
        "max_cells_used": rts_int(
            r"([\d,]+)\s+max cells used"
        ),
        "foreign_alloc": rts_int(
            r"([\d,]+)\s+foreign alloc"
        ),
        "gcs": rts_int(r"([\d,]+)\s+GCs"),
    }

    return result

results = []

print(
    f"{'mode':12} {'ctx':>5} "
    f"{'load_ms':>10} {'init_ms':>10} "
    f"{'cold_ms':>10} {'warm_ms':>10} "
    f"{'pp_tok/s':>10} {'tg_tok/s':>10} "
    f"{'reset_us':>10}"
)

for context in contexts:
    for mode in modes:
        row = parse(root / f"{mode}-c{context}.log")
        row["mode"] = mode

        assert row["context"] == context
        assert row["decode_count"] == 32
        assert row["capacity"] == context + 32

        results.append(row)

        print(
            f"{mode:12} {context:5d} "
            f"{row['load_ms']:10.3f} "
            f"{row['session_init_ms']:10.3f} "
            f"{row['cold_ttfl_ms']:10.3f} "
            f"{row['warm_ttfl_ms']:10.3f} "
            f"{row['prefill_tok_s']:10.3f} "
            f"{row['decode_tok_s']:10.3f} "
            f"{row['reset_ms']*1000:10.3f}"
        )

print("\n=== CONTEXT SCALING ===")

scaling = {}

for mode in modes:
    rows = [r for r in results if r["mode"] == mode]
    base = rows[0]["decode_tok_s"]
    end = rows[-1]["decode_tok_s"]

    scaling[mode] = {
        "context_1_tok_s": base,
        "context_1024_tok_s": end,
        "retention": end / base,
    }

    print(
        mode,
        f"ctx1={base:.3f}",
        f"ctx1024={end:.3f}",
        f"retention={end/base*100:.2f}%",
    )

summary = {
    "stage": "runtime-persistent",
    "heap": "default",
    "warmup_trials": 1,
    "measured_trials": 3,
    "cases": len(results),
    "context_scaling": scaling,
    "results": results,
}

out.write_text(json.dumps(summary, indent=2) + "\n")

print("\nM455 SUMMARY: PASS")
