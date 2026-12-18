import json
import math
import statistics as st
from pathlib import Path

root = Path("benches/m455/a1/persistent")
out = root / "summary.json"
out.unlink(missing_ok=True)

workloads = [
    ("qwen-dual", c)
    for c in [1, 32, 128, 512, 1024]
] + [
    (mode, c)
    for c in [32, 1024]
    for mode in ["qwen-float", "smol-float"]
]

metrics = [
    "prefill_tok_s",
    "decode_tok_s",
    "warm_ttfl_ms",
    "reset_ms",
]


def parse(path, context, mode):
    lines = path.read_text().splitlines()

    assert "M455 PERSISTENT BENCHMARK: PASS" in lines, path

    data = {}

    for line in lines:
        if "=" not in line:
            continue

        k, v = line.split("=", 1)
        data.setdefault(k, []).append(v)

    assert data["context"] == [str(context)]
    assert data["capacity"] == [str(context + 32)]
    assert data["decode_count"] == ["32"]
    assert data["trials"] == ["2"]
    assert data["trial"] == ["0", "1"]

    if mode == "qwen-dual":
        assert data["backend"] == ["dual-d4"]

    if mode == "qwen-float":
        assert data["backend"] == ["halfvec"]

    result = {"backend": data["backend"][0]}

    for key in metrics:
        assert len(data[key]) == 2, (path, key)

        x = float(data[key][1])

        assert math.isfinite(x) and x > 0, (
            path, key, x
        )

        result[key] = x

    return result


def spread(xs):
    return (max(xs) - min(xs)) / st.median(xs) * 100


rows = []

print(
    f"{'mode':12} {'ctx':>5} "
    f"{'a0_pp':>9} {'a1_pp':>9} {'pp_x':>7} "
    f"{'a0_tg':>9} {'a1_tg':>9} {'tg_x':>7} "
    f"{'pair_x':>8} "
    f"{'spread0%':>9} {'spread1%':>9}"
)

for mode, context in workloads:
    samples = {"a0": [], "a1": []}

    for round_id in range(4):
        for version in ["a0", "a1"]:
            path = root / (
                f"{mode}-c{context}-r{round_id}-{version}.log"
            )

            samples[version].append(
                parse(path, context, mode)
            )

        assert (
            samples["a0"][-1]["backend"]
            == samples["a1"][-1]["backend"]
        )

    med = {
        version: {
            key: st.median(
                [x[key] for x in samples[version]]
            )
            for key in metrics
        }
        for version in ["a0", "a1"]
    }

    a0 = med["a0"]
    a1 = med["a1"]

    pp_x = a1["prefill_tok_s"] / a0["prefill_tok_s"]
    tg_x = a1["decode_tok_s"] / a0["decode_tok_s"]

    paired_tg = [
        b["decode_tok_s"] / a["decode_tok_s"]
        for a, b in zip(samples["a0"], samples["a1"])
    ]

    spread0 = spread([
        x["decode_tok_s"] for x in samples["a0"]
    ])

    spread1 = spread([
        x["decode_tok_s"] for x in samples["a1"]
    ])

    row = {
        "mode": mode,
        "context": context,
        "samples": samples,
        "median": med,
        "prefill_speedup": pp_x,
        "decode_speedup": tg_x,
        "paired_decode_speedups": paired_tg,
        "median_paired_decode_speedup": st.median(paired_tg),
        "a0_decode_spread_pct": spread0,
        "a1_decode_spread_pct": spread1,
        "stable": max(spread0, spread1) <= 5,
    }

    rows.append(row)

    print(
        f"{mode:12} {context:5d} "
        f"{a0['prefill_tok_s']:9.3f} "
        f"{a1['prefill_tok_s']:9.3f} "
        f"{pp_x:7.3f} "
        f"{a0['decode_tok_s']:9.3f} "
        f"{a1['decode_tok_s']:9.3f} "
        f"{tg_x:7.3f} "
        f"{st.median(paired_tg):8.3f} "
        f"{spread0:9.2f} {spread1:9.2f}"
    )

assert len(rows) == 9

summary = {
    "stage": "M4.5.5.5.1-C",
    "baseline": "frozen persistent A0",
    "candidate": "A1 AV loop interchange",
    "workloads": len(rows),
    "process_runs": 72,
    "decode_count": 32,
    "process_rounds": 4,
    "internal_trials": 2,
    "discard_internal_trial": 0,
    "heap": "default",
    "results": rows,
    "unstable_workloads": [
        {
            "mode": r["mode"],
            "context": r["context"]
        }
        for r in rows
        if not r["stable"]
    ],
    "production_integration": False,
}

out.write_text(json.dumps(summary, indent=2) + "\n")

print("\nM455 A1 RUNTIME MEASUREMENT: PASS")
print("Unstable workloads:", summary["unstable_workloads"])
