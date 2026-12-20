import os
import math
import subprocess
from pathlib import Path
from importlib import import_module

base = import_module("accept-m552")

root = Path("benches/baseline/m642")
out = root / "ablation"
out.mkdir(parents=True, exist_ok=True)

name, var, vocab = next(
    m for m in base.MODELS if m[0] == "qwen"
)

ref = root / "qwen-cpu-native.bin"

with ref.open("rb") as f:
    x = base.read_row(f, vocab)

norm = math.fsum(v*v for v in x)

def top(z):
    return sorted(
        range(vocab),
        key=lambda i: (-z[i], i)
    )[:5]

print(
    f"{'operator':<10}"
    f"{'relative_l2':>16}"
    f"{'max_abs':>16}"
    f"{'top5':>8}"
    f"{'status':>8}",
    flush=True
)

for op in ("none", "add", "gate", "rms", "head", "all"):
    dest = out / f"{op}.bin"
    dest.unlink(missing_ok=True)

    env = dict(
        os.environ,
        MT_GENERATED_OPS=op,
        MT_VALIDATION_BIN=str(dest.resolve())
    )

    with (out / f"{op}.log").open("w") as log:
        subprocess.run(
            [
                "build/validate-runtime",
                "generated", "dual",
                os.environ[var], str(vocab)
            ],
            env=env,
            stdout=log,
            stderr=subprocess.STDOUT,
            check=True
        )

    with dest.open("rb") as f:
        y = base.read_row(f, vocab)

    rel = math.sqrt(
        math.fsum(
            (a-b)**2 for a,b in zip(x,y)
        ) / max(norm, 1e-30)
    )

    err = max(abs(a-b) for a,b in zip(x,y))
    same = top(x) == top(y)

    ok = (
        all(math.isfinite(v) for v in y)
        and rel <= 1e-5
        and same
    )

    print(
        f"{op:<10}"
        f"{rel:16.8e}"
        f"{err:16.8e}"
        f"{str(same):>8}"
        f"{'PASS' if ok else 'FAIL':>8}",
        flush=True
    )
