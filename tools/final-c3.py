"""Run one C3 acceptance stage from the repository root and retain its logs."""
import argparse
import json
import math
import os
from pathlib import Path
import platform
from statistics import median
import subprocess
import sys
import tempfile
import time

CORE = ("test-ad graph test-cpu-stack validate-m10 validate-c31 test-native-compile "
        "test-aot test-gemm bench-expr bench-tensor bench-cpu-views bench-cpu-memory "
        "bench-cpu-arena bench-c31").split()
CONTEXTS = (1, 32, 128, 512, 1024)


def commands(stage, root):
    if stage == "core":
        for target in CORE:
            yield ["make", "-j1", target]
        return
    backend = stage.split("-")[-1]
    if stage.startswith("bench-"):
        yield ["make", "-j1", backend]
        yield [sys.executable, "tools/benchmark-runtime.py", "--backend", backend,
               "--logits", "last", "--contexts", *map(str, CONTEXTS),
               "--decode-count", "64", "--repeats", "2", "--trials", "3",
               "--out", str(root / "rates")]
        return
    targets = ["test-gemm", "cpu"] if backend == "cpu" else ["test-aot-metal", "metal-check", "metal"]
    for target in targets:
        yield ["make", "-j1", target]
    yield [sys.executable, "tools/validate-runtime.py", "--backend", backend,
           "--suite", "full", "--out", str(root)]


def rates(folder, backend):
    rows = []
    for model in ("qwen", "smol"):
        for ctx in CONTEXTS:
            for mode in ("native", "generated"):
                metrics = {"prefill_tok_s": [], "decode_tok_s": []}
                for repeat in range(2):
                    path = folder / f"{model}-{backend}-{ctx}-{mode}-{repeat}.bench.log"
                    lines = path.read_text().splitlines()
                    for key, values in metrics.items():
                        samples = [float(line.split("=", 1)[1]) for line in lines
                                   if line.startswith(key + "=")]
                        if len(samples) != 3 or not all(math.isfinite(x) and x > 0 for x in samples):
                            raise ValueError(f"{path}: invalid {key} samples")
                        values.extend(samples)
                rows.append(dict(model=model, context=ctx, mode=mode,
                                 **{key: median(v) for key, v in metrics.items()}))
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stage", choices=("core", "cpu", "metal", "bench-cpu", "bench-metal"))
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()
    stage = args.stage
    base = Path("benches/validation/c3")
    if args.dry_run:
        for cmd in commands(stage, base / "RUN"):
            print(*cmd)
        return
    if stage != "core":
        for var in ("QWEN", "SMOL"):
            if not Path(os.environ.get(var, "")).is_file():
                parser.error(f"{var} must point to a GGUF file")
    base.mkdir(parents=True, exist_ok=True)
    root = Path(tempfile.mkdtemp(prefix=stage + "-", dir=base))
    print("C3 results:", root, flush=True)
    report = dict(stage=stage, status="running", platform=platform.platform(),
                  python=platform.python_version(), jobs=[])
    for name, cmd in [("commit", ["git", "rev-parse", "HEAD"]),
                      ("changes", ["git", "status", "--porcelain", "-uno"]),
                      ("compiler", ["mhs", "--version"])]:
        try:
            report[name] = subprocess.check_output(cmd, text=True, stderr=subprocess.DEVNULL).strip()
        except (OSError, subprocess.CalledProcessError):
            report[name] = None

    def save():
        temp = root / "summary.tmp"
        temp.write_text(json.dumps(report, indent=2) + "\n")
        temp.replace(root / "summary.json")

    # A filtered graph run or a make dry-run must never count as acceptance.
    env = os.environ.copy()
    for key in ("MAKEFLAGS", "MFLAGS", "GNUMAKEFLAGS", "TEST_ARGS",
                "MT_VALIDATE_SELECTIVE", "MT_VALIDATE_LAYER_BATCH",
                "MT_CPU_PREFILL", "MT_METAL_PREFILL"):
        env.pop(key, None)
    save()
    try:
        for number, cmd in enumerate(commands(stage, root), 1):
            path = root / f"{number:02}.log"
            print("+", *cmd, flush=True)
            job = dict(command=cmd, log=path.name)
            report["jobs"].append(job)
            start = time.monotonic()
            with path.open("w") as log:
                result = subprocess.run(cmd, env=env, stdout=log, stderr=subprocess.STDOUT)
            job.update(seconds=round(time.monotonic()-start, 3), exit_code=result.returncode)
            print("\n".join(path.read_text(errors="replace").splitlines()[-4:]), flush=True)
            result.check_returncode()
            save()
        if stage.startswith("bench-"):
            report["rates"] = rates(root / "rates", stage.split("-")[-1])
            print("model context mode prefill_tok_s decode_tok_s")
            for row in report["rates"]:
                print("{model} {context} {mode} {prefill_tok_s:.3f} {decode_tok_s:.3f}".format(**row))
        report["status"] = "pass"
    except BaseException as exc:
        report.update(status="fail", error=str(exc))
        raise
    finally:
        save()
    print(f"C3 {stage} PASS", root / "summary.json")


if __name__ == "__main__":
    main()
