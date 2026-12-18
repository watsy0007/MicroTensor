import os
import csv
import time
import random
import statistics
import subprocess
from pathlib import Path

root = Path("benches/m4363c4c/prepared")
root.mkdir(parents=True, exist_ok=True)

model = os.environ["QWEN"]

executables = {
    "baseline": str(root / "baseline/validate-sequence"),
    "prepared": "./build/validate-sequence",
}

modes = {
    "float": ([], "halfvec"),
    "dual": (["--dual-int8"], "dual-d4"),
}

lengths = [1, 8, 32, 64]
repeats = 5

rng = random.Random(436346)
tokens = [0, 1, 17] + [
    rng.randrange(151936)
    for _ in range(61)
]

order_rng = random.Random(436347)

def run(version, mode, n):
    flags, backend = modes[mode]

    cmd = [
        executables[version],
        model,
        *flags,
        "--quiet",
        "--tokens",
        ",".join(map(str, tokens[:n])),
    ]

    start = time.perf_counter_ns()

    p = subprocess.run(
        cmd,
        capture_output=True,
        text=True,
        check=True,
    )

    elapsed = (time.perf_counter_ns() - start) / 1e9

    lines = p.stdout.splitlines()

    assert lines.count(f"backend={backend}") == 1
    assert lines.count("sequence_forward=completed") == 1

    return elapsed

rows = []

with (root / "trials.csv").open("w") as f:
    writer = csv.writer(f)

    writer.writerow([
        "length", "mode", "version",
        "trial", "elapsed_s", "tok_s",
    ])

    for n in lengths:
        for mode in modes:
            for version in executables:
                run(version, mode, n)

            for trial in range(repeats):
                order = list(executables)
                order_rng.shuffle(order)

                for version in order:
                    elapsed = run(version, mode, n)

                    row = (
                        n, mode, version, trial,
                        elapsed, n / elapsed,
                    )

                    rows.append(row)
                    writer.writerow(row)
                    f.flush()

                    print(
                        f"n={n:2d} "
                        f"mode={mode:5s} "
                        f"version={version:8s} "
                        f"trial={trial} "
                        f"ms={elapsed*1000:.3f}",
                        flush=True,
                    )

print("\n=== PREPARED PERFORMANCE SUMMARY ===")
print(
    f"{'n':>4} {'mode':>6} "
    f"{'baseline_ms':>12} {'prepared_ms':>12} "
    f"{'base_tok_s':>11} {'new_tok_s':>11} "
    f"{'speedup':>9}"
)

for n in lengths:
    for mode in modes:
        med = {}

        for version in executables:
            med[version] = statistics.median(
                r[4] for r in rows
                if r[:3] == (n, mode, version)
            )

        a = med["baseline"]
        b = med["prepared"]

        print(
            f"{n:4d} {mode:>6s} "
            f"{a*1000:12.3f} {b*1000:12.3f} "
            f"{n/a:11.3f} {n/b:11.3f} "
            f"{a/b:9.3f}"
        )
