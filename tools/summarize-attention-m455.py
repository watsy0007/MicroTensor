import json
import math
from pathlib import Path

root = Path("benches/m455/attention/profile")
out = root / "summary.json"
out.unlink(missing_ok=True)

stages = [
    "kv_write",
    "qk_dot",
    "softmax",
    "av_accumulate",
    "attention_total",
]

workloads = [
    ("qwen-dual", c, 28, 16)
    for c in [1, 32, 128, 512, 1024]
] + [
    (mode, c, layers, heads)
    for mode, layers, heads in [
        ("qwen-float", 28, 16),
        ("smol-float", 30, 9),
    ]
    for c in [32, 1024]
]


def parse(path):
    lines = path.read_text().splitlines()

    assert "M455 PERSISTENT BENCHMARK: PASS" in lines, path

    values = {}

    for line in lines:
        if "=" not in line:
            continue

        key, value = line.split("=", 1)

        try:
            x = float(value)
        except ValueError:
            continue

        assert math.isfinite(x), (path, key)
        values.setdefault(key, []).append(x)

    return values


def one(data, key):
    v = data[key]
    assert len(v) == 1, (key, v)
    return v[0]


def process_loop_ms(data):
    # Include all executed tokens, including warmup.
    return (
        one(data, "cold_ttfl_ms")
        + sum(data["warm_ttfl_ms"])
        + sum(data["prefill_ms"])
        + sum(data["decode_ms"])
    )


results = []

print(
    f"{'mode':12} {'ctx':>5} "
    f"{'attn%':>8} {'kv%':>8} "
    f"{'qk%':>8} {'soft%':>8} "
    f"{'av%':>8} {'other%':>8} "
    f"{'overhead%':>10}"
)

for mode, context, layers, heads in workloads:
    stem = root / f"{mode}-c{context}"

    base = parse(Path(str(stem) + ".base.log"))
    prof = parse(Path(str(stem) + ".profile.log"))

    for data in [base, prof]:
        assert one(data, "context") == context
        assert one(data, "decode_count") == 16
        assert one(data, "capacity") == context + 16
        assert data["trial"] == [0, 1]

    tokens = 1 + 2 * (1 + context + 16)

    # Cold TTFL + two warm TTFLs + two full sequences.
    n = context + 16
    expected_positions = layers * (3 + n * (n + 1))

    expected_calls = {
        "kv_write": tokens * layers,
        "qk_dot": tokens * layers * heads,
        "softmax": tokens * layers * heads,
        "av_accumulate": tokens * layers * heads,
        "attention_total": tokens * layers,
    }

    times = {}
    calls = {}

    for stage in stages:
        prefix = "attention_profile_" + stage

        times[stage] = one(prof, prefix + "_ns") / 1e6
        calls[stage] = int(one(prof, prefix + "_calls"))

        assert calls[stage] == expected_calls[stage], (
            mode, context, stage, calls[stage],
            expected_calls[stage]
        )

    assert one(
        prof, "attention_profile_positions"
    ) == expected_positions

    total = times["attention_total"]
    parts = sum(times[s] for s in stages[:-1])

    assert 0 < parts <= total

    base_loop = process_loop_ms(base)
    prof_loop = process_loop_ms(prof)

    assert total <= prof_loop

    shares = {
        s: times[s] / total
        for s in stages[:-1]
    }

    other = (total - parts) / total

    row = {
        "mode": mode,
        "context": context,
        "executed_tokens": tokens,
        "expected_positions": expected_positions,
        "stage_calls": calls,
        "stage_ms": times,
        "attention_share": total / prof_loop,
        "stage_shares": shares,
        "unattributed_share": other,
        "baseline_loop_ms": base_loop,
        "profile_loop_ms": prof_loop,
        "profile_overhead_estimate":
            prof_loop / base_loop - 1,
        "baseline_decode_tok_s":
            base["decode_tok_s"][1],
        "profile_decode_tok_s":
            prof["decode_tok_s"][1],
    }

    results.append(row)

    print(
        f"{mode:12} {context:5d} "
        f"{row['attention_share']*100:8.2f} "
        f"{shares['kv_write']*100:8.2f} "
        f"{shares['qk_dot']*100:8.2f} "
        f"{shares['softmax']*100:8.2f} "
        f"{shares['av_accumulate']*100:8.2f} "
        f"{other*100:8.2f} "
        f"{row['profile_overhead_estimate']*100:10.2f}"
    )

summary = {
    "stage": "M4.5.5.4",
    "cases": len(results),
    "stage_count_gate": True,
    "measurement_scope": "all executed tokens",
    "heap": "default",
    "results": results,
}

out.write_text(json.dumps(summary, indent=2) + "\n")

print("\nM455 ATTENTION PROFILE: PASS")
