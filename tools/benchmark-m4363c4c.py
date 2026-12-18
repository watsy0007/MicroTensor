#!/usr/bin/env python3

import csv
import json
import os
import random
import re
import statistics
import subprocess
import time
from pathlib import Path

import numpy as np

ROOT = Path("benches/m4363c4c")
ROOT.mkdir(parents=True, exist_ok=True)

MODEL = os.environ["QWEN"]
EXE = "./build/validate-sequence"

MODES = {
    "float":   ([], "halfvec"),
    "int8":    (["--int8"], "vec2-hw"),
    "dual":    (["--dual-int8"], "dual-d4"),
    "outlier": (["--outlier-int8"], "outlier-o0"),
}

LENGTHS = [1, 8, 32, 64]
REPEATS = 5
WARMUP = 1

rng = random.Random(436344)
tokens = [0, 1, 17] + [
    rng.randrange(151936)
    for _ in range(max(LENGTHS) - 3)
]

order_rng = random.Random(436345)

assert Path(MODEL).is_file()
assert Path(EXE).is_file()

rows = []

def run(mode, length, trial, warmup):
    flags, expected_backend = MODES[mode]

    cmd = [
        EXE,
        MODEL,
        *flags,
        "--quiet",
        "--tokens",
        ",".join(map(str, tokens[:length])),
    ]

    start = time.perf_counter_ns()

    p = subprocess.run(
        cmd,
        capture_output=True,
        text=True,
        check=False,
    )

    elapsed = (
        time.perf_counter_ns() - start
    ) / 1e9

    tag = (
        f"n{length}-{mode}-"
        f"{'warmup' if warmup else 'trial'}{trial}"
    )

    (ROOT / f"{tag}.out").write_text(p.stdout)
    (ROOT / f"{tag}.err").write_text(p.stderr)

    if p.returncode != 0:
        raise RuntimeError(
            f"{tag}: exit={p.returncode}"
        )

    backends = re.findall(
        r"^backend=(.+)$",
        p.stdout,
        re.MULTILINE,
    )

    if backends != [expected_backend]:
        raise RuntimeError(
            f"{tag}: unexpected backend {backends}"
        )

    if p.stdout.splitlines().count(
        "sequence_forward=completed"
    ) != 1:
        raise RuntimeError(
            f"{tag}: incomplete forward"
        )

    result = {
        "length": length,
        "mode": mode,
        "backend": expected_backend,
        "trial": trial,
        "elapsed_s": elapsed,
        "tok_s": length / elapsed,
    }

    print(
        f"{tag:28s} "
        f"elapsed_s={elapsed:.6f} "
        f"tok_s={length / elapsed:.3f}",
        flush=True,
    )

    return result


with (ROOT / "config.json").open("w") as f:
    json.dump({
        "lengths": LENGTHS,
        "tokens": tokens,
        "repeats": REPEATS,
        "warmup": WARMUP,
        "scope": "process_end_to_end",
    }, f, indent=2)


with (ROOT / "trials.csv").open("w") as f:
    writer = csv.DictWriter(
        f,
        fieldnames=[
            "length",
            "mode",
            "backend",
            "trial",
            "elapsed_s",
            "tok_s",
        ],
    )

    writer.writeheader()

    for length in LENGTHS:
        for trial in range(WARMUP):
            for mode in MODES:
                run(mode, length, trial, True)

        for trial in range(REPEATS):
            order = list(MODES)
            order_rng.shuffle(order)

            for mode in order:
                row = run(
                    mode, length, trial, False
                )

                rows.append(row)
                writer.writerow(row)
                f.flush()


summary = []

print("\n=== PERFORMANCE SUMMARY ===")

print(
    f"{'length':>6} "
    f"{'mode':>8} "
    f"{'median_ms':>12} "
    f"{'p10_ms':>12} "
    f"{'p90_ms':>12} "
    f"{'tok_s':>10} "
    f"{'speedup':>9}"
)

for length in LENGTHS:
    baseline = statistics.median([
        r["elapsed_s"]
        for r in rows
        if r["length"] == length
        and r["mode"] == "float"
    ])

    for mode in MODES:
        times = [
            r["elapsed_s"]
            for r in rows
            if r["length"] == length
            and r["mode"] == mode
        ]

        median = statistics.median(times)
        p10, p90 = np.percentile(times, [10, 90])

        result = {
            "length": length,
            "mode": mode,
            "median_ms": median * 1000,
            "p10_ms": float(p10) * 1000,
            "p90_ms": float(p90) * 1000,
            "tok_s": length / median,
            "speedup": baseline / median,
        }

        summary.append(result)

        print(
            f"{length:6d} "
            f"{mode:>8s} "
            f"{median * 1000:12.3f} "
            f"{p10 * 1000:12.3f} "
            f"{p90 * 1000:12.3f} "
            f"{length / median:10.3f} "
            f"{baseline / median:9.3f}"
        )

with (ROOT / "summary.json").open("w") as f:
    json.dump(summary, f, indent=2)
