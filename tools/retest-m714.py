#!/usr/bin/env python3

import argparse
import os
import re
import subprocess
import statistics as st
import time
from pathlib import Path

p = argparse.ArgumentParser()
p.add_argument("--backend", choices=["cpu", "metal"], required=True)
p.add_argument("--ctx", type=int, default=1)
p.add_argument("--kernel", choices=["native", "generated"], default="generated")
p.add_argument("--cooldown", type=int, default=30)
a = p.parse_args()

out = (
    Path("benches/baseline/m714-retest")
    / a.backend
    / f"ctx{a.ctx}-{a.kernel}"
)
out.mkdir(parents=True, exist_ok=True)

exe = (
    "build/validate-runtime"
    if a.backend == "cpu"
    else "build/macos/validate-runtime"
)

args = (
    [exe, a.kernel]
    + (["dual"] if a.backend == "cpu" else [])
    + [os.environ["QWEN"], str(a.ctx), "32", "3"]
)

order = [
    "legacy", "planned", "planned", "legacy",
    "planned", "legacy", "legacy", "planned",
]

metrics = [
    "session_init_ms",
    "prefill_tok_s",
    "decode_tok_s",
    "warm_ttfl_ms",
]

results = {"legacy": [], "planned": []}

print("=== M714 CONTROLLED RETEST ===", flush=True)
print("command:", args, flush=True)
print("order:", " ".join(order), flush=True)
print("cooldown:", a.cooldown, "seconds", flush=True)

for i, plan in enumerate(order):
    if a.cooldown:
        time.sleep(a.cooldown)

    env = dict(
        os.environ,
        MT_FFN_PLAN=plan,
        MT_METAL_PROFILE="1",
        MT_GENERATED_OPS="all",
    )

    log = out / f"{i:02d}-{plan}.log"

    with log.open("w") as f:
        subprocess.run(
            args,
            stdout=f,
            stderr=subprocess.STDOUT,
            env=env,
            check=True,
        )

    text = log.read_text()

    if "M455 PERSISTENT BENCHMARK: PASS" not in text:
        raise RuntimeError(f"Incomplete benchmark: {log}")

    row = {}

    for metric in metrics:
        values = [
            float(x) for x in re.findall(
                rf"^{metric}=([^\s]+)",
                text,
                re.MULTILINE,
            )
        ]

        expected = 1 if metric == "session_init_ms" else 3

        if len(values) != expected:
            raise RuntimeError(f"{log}: invalid {metric}")

        row[metric] = st.median(values)

    results[plan].append(row)

    print(
        f"{i+1}/8 {plan:<7} "
        f"init={row['session_init_ms']:.3f}ms "
        f"pp={row['prefill_tok_s']:.3f} "
        f"tg={row['decode_tok_s']:.3f} "
        f"warm={row['warm_ttfl_ms']:.3f}ms",
        flush=True,
    )

print("\n=== M714 RETEST SUMMARY ===")

for metric in metrics:
    old = [r[metric] for r in results["legacy"]]
    new = [r[metric] for r in results["planned"]]

    m0 = st.median(old)
    m1 = st.median(new)

    higher = metric.endswith("tok_s")

    if min(m0, m1) <= 0:
        speedup = "N/A"
    else:
        speedup = f"{(m1/m0 if higher else m0/m1):.3f}x"

    print(
        f"{metric:<20} "
        f"legacy={m0:10.3f} "
        f"planned={m1:10.3f} "
        f"speedup={speedup}"
    )

    for plan, values in [("legacy", old), ("planned", new)]:
        spread = (
            (max(values) - min(values))
            / st.median(values) * 100
        ) if st.median(values) > 0 else float("nan")

        print(
            f"  {plan:<7} "
            f"min={min(values):.3f} "
            f"max={max(values):.3f} "
            f"spread={spread:.2f}%"
        )

print("\n=== M714 PAIRED SPEEDUP ===")

for metric in ("prefill_tok_s", "decode_tok_s"):
    old = [r[metric] for r in results["legacy"]]
    new = [r[metric] for r in results["planned"]]

    ratios = [b/a for a, b in zip(old, new)]

    print(
        f"{metric:<20} "
        f"pairs={' '.join(f'{x:.3f}x' for x in ratios)} "
        f"geomean={st.geometric_mean(ratios):.3f}x"
    )

print("\nM714 CONTROLLED RETEST: COMPLETE")
