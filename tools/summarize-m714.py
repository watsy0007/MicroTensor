#!/usr/bin/env python3

import argparse
import math
import re
import statistics
from pathlib import Path

p = argparse.ArgumentParser()
p.add_argument(
    "--root", type=Path,
    default=Path("benches/baseline/m714/perf")
)
a = p.parse_args()

metrics = [
    "session_init_ms",
    "cold_ttfl_ms",
    "warm_ttfl_ms",
    "prefill_tok_s",
    "decode_tok_s",
    "reset_ms",
    "peak_rss_bytes",
]

data = {}
warnings = []

for backend in ("cpu", "metal"):
    for plan in ("legacy", "planned"):
        for model in ("qwen", "smol"):
            for ctx in (1, 128, 1024):
                for mode in ("native", "generated"):
                    values = {m: [] for m in metrics}
                    key = (backend, model, ctx, mode, plan)

                    for repeat in range(2):
                        path = (
                            a.root / backend / plan /
                            f"{model}-{backend}-{ctx}-{mode}-{repeat}.bench.log"
                        )

                        if not path.exists():
                            warnings.append(f"MISSING: {path}")
                            continue

                        text = path.read_text()

                        if "M455 PERSISTENT BENCHMARK: PASS" not in text:
                            warnings.append(f"INCOMPLETE: {path}")
                            continue

                        for metric in metrics:
                            found = re.findall(
                                rf"^{metric}=([^\s]+)",
                                text, re.MULTILINE
                            )

                            expected = 3 if metric in (
                                "warm_ttfl_ms",
                                "prefill_tok_s",
                                "decode_tok_s",
                                "reset_ms",
                            ) else 1

                            try:
                                nums = [float(x) for x in found]
                            except ValueError:
                                nums = []

                            if len(nums) != expected or not all(
                                math.isfinite(x) and x >= 0
                                for x in nums
                            ):
                                warnings.append(
                                    f"INVALID: {path}: {metric}"
                                )
                                continue

                            values[metric].extend(nums)

                    data[key] = values


def median(key, metric):
    values = data[key][metric]
    expected = 6 if metric in (
        "warm_ttfl_ms",
        "prefill_tok_s",
        "decode_tok_s",
        "reset_ms",
    ) else 2

    if len(values) != expected:
        return None

    return statistics.median(values)


def fmt(value):
    return "N/A" if value is None else f"{value:.3f}"


def ratio(old, new, higher=True):
    if old is None or new is None or min(old, new) <= 0:
        return None

    return new / old if higher else old / new


def change(old, new):
    if old is None or new is None or old <= 0:
        return "N/A"

    return f"{(new / old - 1) * 100:+.2f}%"


keys = sorted({k[:4] for k in data})
ratios = {}
regressions = []

print("=== M714 THROUGHPUT SUMMARY ===")
print(
    f"{'backend':<7} {'model':<5} {'ctx':>5} "
    f"{'kernel':<10} "
    f"{'pp_old':>10} {'pp_new':>10} {'pp_x':>8} "
    f"{'tg_old':>10} {'tg_new':>10} {'tg_x':>8}"
)

for key in keys:
    old = key + ("legacy",)
    new = key + ("planned",)

    pp0 = median(old, "prefill_tok_s")
    pp1 = median(new, "prefill_tok_s")
    tg0 = median(old, "decode_tok_s")
    tg1 = median(new, "decode_tok_s")

    pp = ratio(pp0, pp1)
    tg = ratio(tg0, tg1)

    backend, model, ctx, mode = key

    print(
        f"{backend:<7} {model:<5} {ctx:>5} {mode:<10} "
        f"{fmt(pp0):>10} {fmt(pp1):>10} {fmt(pp):>8} "
        f"{fmt(tg0):>10} {fmt(tg1):>10} {fmt(tg):>8}"
    )

    group = ratios.setdefault((backend, mode), [[], []])

    for i, (name, value) in enumerate(
        (("prefill", pp), ("decode", tg))
    ):
        if value is not None:
            group[i].append(value)

            if value < 0.95:
                regressions.append(
                    f"{backend} {model} ctx={ctx} "
                    f"{mode} {name}: {value:.3f}x"
                )

print("\n=== M714 LATENCY SUMMARY (ms) ===")

print(
    f"{'backend':<7} {'model':<5} {'ctx':>5} "
    f"{'kernel':<10} "
    f"{'init_old':>10} {'init_new':>10} {'init_delta':>11} "
    f"{'cold_x':>8} {'warm_x':>8} {'reset_x':>8}"
)

for key in keys:
    old = key + ("legacy",)
    new = key + ("planned",)

    init0 = median(old, "session_init_ms")
    init1 = median(new, "session_init_ms")

    speedups = [
        ratio(median(old, m), median(new, m), False)
        for m in ("cold_ttfl_ms", "warm_ttfl_ms", "reset_ms")
    ]

    backend, model, ctx, mode = key

    print(
        f"{backend:<7} {model:<5} {ctx:>5} {mode:<10} "
        f"{fmt(init0):>10} {fmt(init1):>10} "
        f"{change(init0, init1):>11} "
        + " ".join(f"{fmt(x):>8}" for x in speedups)
    )

print("\n=== M714 MEMORY SUMMARY (MiB) ===")

for key in keys:
    old = median(key + ("legacy",), "peak_rss_bytes")
    new = median(key + ("planned",), "peak_rss_bytes")

    backend, model, ctx, mode = key

    print(
        f"{backend:<7} {model:<5} {ctx:>5} {mode:<10} "
        f"legacy={fmt(None if old is None else old / 1048576):>10} "
        f"planned={fmt(None if new is None else new / 1048576):>10} "
        f"delta={change(old, new)}"
    )

print("\n=== M714 AGGREGATE SPEEDUP ===")

for (backend, mode), (pp, tg) in sorted(ratios.items()):
    print(
        f"{backend:<7} {mode:<10} "
        f"prefill={fmt(statistics.geometric_mean(pp) if pp else None)}x "
        f"({len(pp)}/6) "
        f"decode={fmt(statistics.geometric_mean(tg) if tg else None)}x "
        f"({len(tg)}/6)"
    )

print("\n=== M714 REGRESSION CANDIDATES (>5%) ===")

if regressions:
    print("\n".join(regressions))
else:
    print("NONE among complete comparisons")

print("\n=== M714 DATA COMPLETENESS ===")

if warnings:
    print("\n".join(warnings))
    print(f"WARNING: {len(warnings)} data issues")
else:
    print("96/96 benchmark logs complete")

print("\n=== M714 SUMMARY END ===")
