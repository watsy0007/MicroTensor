import ctypes as ct
import hashlib
import json
import math
import statistics
import time
from pathlib import Path

import numpy as np

build = Path("build/m455-a1")
root = Path("benches/m455/a1")
root.mkdir(parents=True, exist_ok=True)

summary_path = root / "summary.json"
summary_path.unlink(missing_ok=True)

P = ct.POINTER(ct.c_float)
I = ct.c_int64

rng = np.random.default_rng(4551)

libs = {}
kernels = {}

for name in ["a0", "a1"]:
    lib = ct.CDLL(
        str((build / f"libattention-{name}.so").resolve())
    )

    fn = getattr(lib, f"mt_attend_{name}")
    fn.argtypes = [I] * 6 + [P] * 7
    fn.restype = None

    libs[name] = lib
    kernels[name] = fn


def ptr(x):
    assert x.dtype == np.float32
    assert x.flags.c_contiguous
    return x.ctypes.data_as(P)


def equal_bits(a, b):
    return np.array_equal(
        a.view(np.uint32),
        b.view(np.uint32)
    )


def digest(x):
    return hashlib.sha256(x.tobytes()).hexdigest()


def random_f32(shape, scale=1.0):
    return (
        rng.standard_normal(shape).astype(np.float32)
        * np.float32(scale)
    )


def prepare(k, h, kv, context, capacity,
            layer, layers, scale):

    width = kv * k

    q = random_f32(h * k, scale)
    key = random_f32(width, scale)
    value = random_f32(width, scale)

    kc = random_f32((layers, capacity, width), scale)
    vc = random_f32((layers, capacity, width), scale)

    return q, key, value, kc, vc


def bind(fn, k, h, kv, context, capacity,
         layer, q, key, value, kc, vc):

    scores = np.full(capacity, np.nan, dtype=np.float32)
    out = np.full(h * k, np.nan, dtype=np.float32)

    args = (
        k, h, kv, capacity, layer, context - 1,
        ptr(q), ptr(key), ptr(value),
        ptr(kc), ptr(vc), ptr(scores), ptr(out)
    )

    def call():
        fn(*args)

    return call, scores, out


def correctness(name, k, h, kv, context,
                capacity, layer, layers, scale):

    q, key, value, kc, vc = prepare(
        k, h, kv, context, capacity,
        layer, layers, scale
    )

    q0 = q.copy()
    key0 = key.copy()
    value0 = value.copy()

    expected_kc = kc.copy()
    expected_vc = vc.copy()

    expected_kc[layer, context - 1] = key
    expected_vc[layer, context - 1] = value

    outputs = {}
    scores = {}

    for version in ["a0", "a1"]:
        ck = kc.copy()
        cv = vc.copy()

        call, sc, out = bind(
            kernels[version],
            k, h, kv, context, capacity,
            layer, q, key, value, ck, cv
        )

        call()

        assert np.isfinite(out).all()
        assert np.isfinite(sc[:context]).all()

        assert equal_bits(ck, expected_kc), (
            name, version, "K cache"
        )

        assert equal_bits(cv, expected_vc), (
            name, version, "V cache"
        )

        assert np.isnan(sc[context:]).all()

        assert equal_bits(q, q0)
        assert equal_bits(key, key0)
        assert equal_bits(value, value0)

        outputs[version] = out.copy()
        scores[version] = sc.copy()

    assert equal_bits(outputs["a0"], outputs["a1"]), (
        name, context, capacity, layer, scale,
        "attention output mismatch"
    )

    assert equal_bits(scores["a0"], scores["a1"]), (
        name, context, "scores mismatch"
    )

    return {
        "model": name,
        "context": context,
        "capacity": capacity,
        "layer": layer,
        "layers": layers,
        "scale": scale,
        "output_sha256": digest(outputs["a0"]),
        "bitwise_equal": True,
        "cache_equal": True,
    }


def measure(call, iterations):
    start = time.perf_counter_ns()

    for _ in range(iterations):
        call()

    return (
        time.perf_counter_ns() - start
    ) / iterations / 1000.0


def benchmark(name, k, h, kv, context):

    q, key, value, kc, vc = prepare(
        k, h, kv, context, context,
        0, 1, 1.0
    )

    calls = {}
    keepalive = []

    for version in ["a0", "a1"]:
        ck = kc.copy()
        cv = vc.copy()

        call, scores, out = bind(
            kernels[version],
            k, h, kv, context, context,
            0, q, key, value, ck, cv
        )

        keepalive.append((ck, cv, scores, out))
        calls[version] = call

    for _ in range(8):
        calls["a0"]()
        calls["a1"]()

    # Target at least ~50 ms per reference sample.
    pilot = measure(calls["a0"], 8)

    iterations = min(
        20000,
        max(8, math.ceil(50000 / pilot))
    )

    samples = {"a0": [], "a1": []}

    # Alternate A/B and B/A.
    for trial in range(8):
        order = (
            ["a0", "a1"]
            if trial % 2 == 0
            else ["a1", "a0"]
        )

        for version in order:
            us = measure(calls[version], iterations)
            samples[version].append(us)

    med = {
        v: statistics.median(samples[v])
        for v in samples
    }

    spread = {
        v: (
            max(samples[v]) - min(samples[v])
        ) / med[v] * 100
        for v in samples
    }

    return {
        "model": name,
        "context": context,
        "iterations": iterations,
        "samples_us": samples,
        "a0_us": med["a0"],
        "a1_us": med["a1"],
        "speedup": med["a0"] / med["a1"],
        "a0_spread_pct": spread["a0"],
        "a1_spread_pct": spread["a1"],
    }


models = [
    ("qwen", 128, 16, 8),
    ("smol", 64, 9, 3),
]

contexts = [1, 8, 32, 128, 256, 512, 1024, 2048]

checks = []

for name, k, h, kv in models:
    for context in contexts:
        for scale in [0.01, 1.0, 8.0]:
            checks.append(
                correctness(
                    name, k, h, kv,
                    context, context,
                    0, 1, scale
                )
            )

    # Exercise layer offsets and unused capacity.
    for context, capacity in [
        (3, 17),
        (17, 64),
        (127, 256),
        (513, 1024),
    ]:
        checks.append(
            correctness(
                name, k, h, kv,
                context, capacity,
                1, 3, 1.0
            )
        )

assert len(checks) == 56

print(f"CORRECTNESS: {len(checks)}/56 PASS")
print()

print(
    f"{'model':8} {'ctx':>6} "
    f"{'a0_us':>12} {'a1_us':>12} "
    f"{'speedup':>9} "
    f"{'a0_spread%':>12} {'a1_spread%':>12}"
)

results = []

for name, k, h, kv in models:
    for context in contexts:
        row = benchmark(name, k, h, kv, context)
        results.append(row)

        print(
            f"{name:8} {context:6d} "
            f"{row['a0_us']:12.3f} "
            f"{row['a1_us']:12.3f} "
            f"{row['speedup']:9.3f} "
            f"{row['a0_spread_pct']:12.2f} "
            f"{row['a1_spread_pct']:12.2f}",
            flush=True
        )

assert len(results) == 16

summary = {
    "stage": "M4.5.5.5.1",
    "reference": "A0",
    "candidate": "A1 AV loop interchange",
    "accumulator": "FP64",
    "kv_storage": "FP32",
    "fp_contract": "off",
    "correctness_passed": len(checks),
    "correctness_total": 56,
    "correctness": checks,
    "benchmark_cases": len(results),
    "results": results,
    "production_integration": False,
}

summary_path.write_text(
    json.dumps(summary, indent=2) + "\n"
)

print("\nM455 A1 NATIVE EXPERIMENT: PASS")
