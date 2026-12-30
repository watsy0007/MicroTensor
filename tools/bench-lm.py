"""Serial CPU training scale sweep with checkpoint and profiling checks."""
import hashlib
import json
import os
from pathlib import Path
import statistics
import subprocess
import tempfile


def trial(name, path, profile):
    env = {k: v for k, v in os.environ.items() if not k.startswith("MT_")}
    flags = ["--profile"] if profile else []
    log = subprocess.check_output(["build/train-lm", *flags, "examples/the-bell.txt", "100",
                                   "--preset", name, "--save", path], env=env, text=True)
    rows = [dict(field.split("=", 1) for field in line.split()) for line in log.splitlines()]
    if rows[-1] != {"saved_step": "100"} or not path.is_file():
        raise RuntimeError(f"{name}: incomplete training")
    return rows


def measure(name, root):
    root.mkdir()
    reference = root / "profile"
    rows = trial(name, reference, True)
    config = next(row for row in rows if "preset" in row)
    shape = {k: int(config[k]) for k in ("batch", "context", "dim", "hidden", "layers")}
    plan = {k[5:]: int(v) for row in rows for k, v in row.items() if k.startswith("plan.")}
    phases, = [row for row in rows if "profile_steps" in row]
    if config["preset"] != name or int(phases["profile_steps"]) != 50:
        raise RuntimeError(f"{name}: unexpected profile")
    times = []
    for i in range(3):
        path = root / f"plain-{i}"
        plain = trial(name, path, False)
        if path.read_bytes() != reference.read_bytes():
            raise RuntimeError(f"{name}: checkpoint mismatch")
        warm, measured = [row for row in plain if "train_ns" in row]
        if (warm["step"], measured["step"]) != ("50", "100"):
            raise RuntimeError(f"{name}: unexpected training blocks")
        times.append(int(measured["train_ns"]) / 50 / 1000)
    step = statistics.median(times)
    rate = shape["batch"] * shape["context"] * 1e6 / step
    print(f"{name:6} {plan['parameters']:8} {plan['arena_bytes']:10} "
          f"{plan['session_payload_bytes']:10} {step:10.1f} {rate:10.0f} BITWISE PASS", flush=True)
    return dict(shape=shape, plan=plan, trials_us=times, step_us=step, tokens_s=rate,
                compile_ns=int(next(r["profile.compile_ns"] for r in rows if "profile.compile_ns" in r)),
                profile_us={k[:-3]: int(v)/50000 for k, v in phases.items() if k.endswith("_ns")},
                checkpoint_sha256=hashlib.sha256(reference.read_bytes()).hexdigest())


if __name__ == "__main__":
    print("preset   params      arena    session    step_us   tokens/s")
    with tempfile.TemporaryDirectory() as directory:
        results = {name: measure(name, Path(directory) / name)
                   for name in ("tiny", "wide", "deep", "long", "batch", "scale")}
    Path("build/lm-scale.json").write_text(json.dumps(results, indent=2, allow_nan=False) + "\n")
