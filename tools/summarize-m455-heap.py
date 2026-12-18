import json
import math
import re

from pathlib import Path
from statistics import median

root = Path("benches/m455/heap")
out = root / "summary.json"
out.unlink(missing_ok=True)

workloads = [
    ("qwen-dual", 32),
    ("qwen-dual", 512),
    ("qwen-float", 32),
    ("smol-float", 32),
]

heaps = ["default", "H1M", "H5M", "H10M"]


def parse(mode, context, heap):
    stem = root / f"{mode}-c{context}-{heap}"

    text = stem.with_suffix(".log").read_text()
    lines = text.splitlines()

    assert "M455 PERSISTENT BENCHMARK: PASS" in lines, stem

    def values(key):
        return [
            float(line.split("=", 1)[1])
            for line in lines
            if line.startswith(key + "=")
        ]

    assert values("context") == [context]
    assert values("decode_count") == [64]
    assert values("capacity") == [context + 64]
    assert values("trial") == [0, 1, 2, 3]

    def measured(key):
        v = values(key)

        assert len(v) == 4, (stem, key, v)
        assert all(math.isfinite(x) and x > 0 for x in v)

        return v[1:]

    def rts_number(pattern):
        m = re.search(pattern, text)

        assert m is not None, (stem, pattern)

        return float(m[1].replace(",", ""))

    timing = {}

    for line in stem.with_suffix(".time").read_text().splitlines():
        key, value = line.split("=", 1)
        timing[key] = float(value)

    assert timing["peak_rss_kib"] > 0

    pp = measured("prefill_tok_s")
    tg = measured("decode_tok_s")
    ttfl = measured("warm_ttfl_ms")

    tokens = 1 + 4 * (1 + context + 64)

    cells = int(rts_number(
        r"([\d,]+)\s+cells allocated"
    ))

    foreign = int(rts_number(
        r"([\d,]+)\s+foreign alloc"
    ))

    return {
        "mode": mode,
        "context": context,
        "decode_count": 64,
        "heap": heap,
        "executed_tokens": tokens,

        "prefill_tok_s": median(pp),
        "decode_tok_s": median(tg),
        "warm_ttfl_ms": median(ttfl),

        "prefill_trials": pp,
        "decode_trials": tg,
        "warm_ttfl_trials": ttfl,

        "decode_spread_pct":
            (max(tg) - min(tg)) / median(tg) * 100,

        "peak_rss_mib":
            timing["peak_rss_kib"] / 1024,

        "wall_s": timing["wall_s"],
        "user_s": timing["user_s"],
        "system_s": timing["system_s"],

        "major_faults": int(timing["major_faults"]),
        "minor_faults": int(timing["minor_faults"]),

        "cells_allocated": cells,
        "foreign_alloc": foreign,

        "process_cells_per_token": cells / tokens,
        "process_foreign_per_token": foreign / tokens,

        "max_cells_used": int(rts_number(
            r"([\d,]+)\s+max cells used"
        )),

        "gcs": int(rts_number(
            r"([\d,]+)\s+GCs"
        )),

        "gc_s": rts_number(
            r"([\d.]+)s gc expired time"
        ),

        "gc_pct": rts_number(
            r"gc expired time\s*=\s*([\d.]+)%"
        ),
    }


results = []

print(
    f"{'mode':12} {'ctx':>5} {'heap':>8} "
    f"{'pp_t/s':>9} {'tg_t/s':>9} "
    f"{'retain%':>9} {'RSS_MiB':>10} "
    f"{'GCs':>7} {'GC%':>7} "
    f"{'live':>9} {'spread%':>8}"
)

for mode, context in workloads:
    rows = [
        parse(mode, context, heap)
        for heap in heaps
    ]

    baseline = rows[0]

    for row in rows:
        row["decode_retention"] = (
            row["decode_tok_s"]
            / baseline["decode_tok_s"]
        )

        row["prefill_retention"] = (
            row["prefill_tok_s"]
            / baseline["prefill_tok_s"]
        )

        row["rss_saved_mib"] = (
            baseline["peak_rss_mib"]
            - row["peak_rss_mib"]
        )

        results.append(row)

        print(
            f"{mode:12} {context:5d} "
            f"{row['heap']:>8} "
            f"{row['prefill_tok_s']:9.3f} "
            f"{row['decode_tok_s']:9.3f} "
            f"{row['decode_retention']*100:9.2f} "
            f"{row['peak_rss_mib']:10.2f} "
            f"{row['gcs']:7d} "
            f"{row['gc_pct']:7.2f} "
            f"{row['max_cells_used']:9d} "
            f"{row['decode_spread_pct']:8.2f}"
        )

print("\n=== HEAP SELECTION ===")

candidates = []

for heap in heaps:
    rows = [r for r in results if r["heap"] == heap]

    min_decode = min(r["decode_retention"] for r in rows)
    min_prefill = min(r["prefill_retention"] for r in rows)
    max_gc = max(r["gc_pct"] for r in rows)
    max_spread = max(r["decode_spread_pct"] for r in rows)

    saved = median(r["rss_saved_mib"] for r in rows)

    eligible = (
        min_decode >= 0.97
        and min_prefill >= 0.97
        and max_gc <= 5.0
        and max_spread <= 5.0
    )

    candidate = {
        "heap": heap,
        "min_decode_retention": min_decode,
        "min_prefill_retention": min_prefill,
        "max_gc_pct": max_gc,
        "max_decode_spread_pct": max_spread,
        "median_rss_saved_mib": saved,
        "eligible": eligible,
    }

    candidates.append(candidate)

    print(
        f"{heap:8}",
        f"decode_min={min_decode*100:.2f}%",
        f"prefill_min={min_prefill*100:.2f}%",
        f"gc_max={max_gc:.2f}%",
        f"spread_max={max_spread:.2f}%",
        f"rss_saved={saved:.2f} MiB",
        f"eligible={eligible}",
    )

eligible = [
    r for r in candidates
    if r["eligible"]
]

selected = (
    max(
        eligible,
        key=lambda r: r["median_rss_saved_mib"]
    )["heap"]
    if eligible else None
)

summary = {
    "stage": "M4.5.5.3",
    "cases": len(results),
    "warmup_trials": 1,
    "measured_trials": 3,
    "selection_thresholds": {
        "min_decode_retention": 0.97,
        "min_prefill_retention": 0.97,
        "max_gc_pct": 5.0,
        "max_decode_spread_pct": 5.0,
    },
    "provisional_heap": selected,
    "candidates": candidates,
    "results": results,
}

out.write_text(json.dumps(summary, indent=2) + "\n")

print("\n=== M455 HEAP SUMMARY ===")
print("cases =", len(results))
print("provisional_heap =", selected)
print("M455 HEAP BENCHMARK: PASS")
