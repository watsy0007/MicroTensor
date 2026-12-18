import json
import os
import subprocess
import hashlib
from pathlib import Path

import numpy as np

root = Path("benches/m451/regression")
root.mkdir(parents=True, exist_ok=True)

summary = root / "summary.json"
summary.unlink(missing_ok=True)

executables = {
    "prepared": Path(
        "benches/m4363c4c/resolved/baseline/validate-sequence"
    ),
    "resolved": Path(
        "benches/m451/baseline/validate-sequence"
    ),
}

models = {
    "qwen": (os.environ["QWEN"], 151936),
    "smol": (os.environ["SMOL"], 49152),
}

fixtures = json.loads(
    Path("tests/fixtures/m4363c4b-tokens.json").read_text()
)

cases = [
    ("qwen", "float", [0, 1, 17], []),
    ("qwen", "dual", [0, 1, 17], ["--dual-int8"]),
    ("qwen", "float", fixtures["A9"], []),
    ("qwen", "dual", fixtures["A9"], ["--dual-int8"]),
    ("smol", "float", [0, 1, 17], []),
    ("smol", "float", [42, 100, 200, 17, 0], []),
]

for exe in executables.values():
    if not exe.is_file():
        raise SystemExit(f"Missing reference binary: {exe}")

def run(exe, model, tokens, flags, vocab, output):
    cmd = [
        str(exe.resolve()),
        model,
        *flags,
        "--logits-only",
        "--tokens",
        ",".join(map(str, tokens)),
    ]

    with output.open("w") as out:
        with output.with_suffix(".err").open("w") as err:
            subprocess.run(
                cmd, stdout=out, stderr=err, check=True
            )

    fields = {}

    for line in output.read_text().splitlines():
        key, sep, value = line.partition("=")
        if sep and (
            key.endswith("_logits")
            or key in ("tokens", "backend", "sequence_forward")
        ):
            assert key not in fields, key
            fields[key] = value

    assert fields["sequence_forward"] == "completed"
    assert json.loads(fields["tokens"]) == tokens

    logits = []

    for pos in range(len(tokens)):
        x = np.asarray(
            json.loads(fields[f"{pos}_logits"]),
            dtype=np.float32,
        )

        assert x.shape == (vocab,), x.shape
        assert np.isfinite(x).all()

        logits.append(x)

    return fields["backend"], logits


rows = []

for i, (name, mode, tokens, flags) in enumerate(cases):
    model, vocab = models[name]

    a_backend, a = run(
        executables["prepared"],
        model, tokens, flags, vocab,
        root / f"{i}-{name}-{mode}-prepared.out",
    )

    b_backend, b = run(
        executables["resolved"],
        model, tokens, flags, vocab,
        root / f"{i}-{name}-{mode}-resolved.out",
    )

    assert a_backend == b_backend

    if name == "qwen":
        assert a_backend == {
            "float": "halfvec",
            "dual": "dual-d4",
        }[mode]

    for pos, (x, y) in enumerate(zip(a, b)):
        equal = bool(
            np.array_equal(
                x.view(np.uint32),
                y.view(np.uint32),
            )
        )

        row = {
            "case": i,
            "model": name,
            "mode": mode,
            "backend": a_backend,
            "position": pos,
            "token": tokens[pos],
            "fp32_bitwise_equal": equal,
            "max_abs": float(np.max(np.abs(x-y))),
        }

        rows.append(row)

        print(
            f"{name:5} {mode:5} case={i} "
            f"pos={pos:3} "
            f"max_abs={row['max_abs']:.8g} "
            f"{'PASS' if equal else 'FAIL'}",
            flush=True,
        )

result = {
    "comparison": "prepared-v1 vs resolved-v2",
    "executables": {
        k: {
            "path": str(v),
            "sha256": hashlib.sha256(
                v.read_bytes()
            ).hexdigest(),
        }
        for k, v in executables.items()
    },
    "positions": len(rows),
    "passed": sum(r["fp32_bitwise_equal"] for r in rows),
    "results": rows,
}

summary.write_text(
    json.dumps(result, indent=2) + "\n"
)

print("\n=== M451 REGRESSION SUMMARY ===")
print(f"positions={result['positions']}")
print(f"passed={result['passed']}")
print(f"failed={result['positions'] - result['passed']}")

assert result["positions"] == result["passed"]
