"""Paired CPU training benchmarks with exact checkpoint comparison."""
import argparse
import re
import statistics
import subprocess
import sys
import tempfile
from pathlib import Path


def invoke(cmd, *args):
    return subprocess.check_output(cmd + list(map(str, args)) + ["+RTS", "-H8M", "-RTS"], text=True)


def compare(root, tmp, stage):
    native = ["build/train-mnist"]
    multi = stage == "multi"
    if multi:
        reference = native + ["--separate-updates"]
        title = "Multi-output Adam"
        stage = "optimizer"
    elif stage == "backward":
        reference = ["build/train-mnist-gemm-reference"]
        title = "Backward GEMM"
    elif stage == "output":
        reference = native + ["--copy-outputs"]
        native = native + ["--separate-updates"]
        title = "Direct outputs"
    else:
        reference = native + ["--reference"]
        native = native + ["--copy-outputs"]
        title = "Adam"
    for ref in (True, False):
        plan = invoke(reference if ref else native, "--inspect", "mlp")
        print("reference" if ref else "native")
        for line in plan.splitlines():
            if line.startswith(("plan.optimizer.", "plan.arena_bytes", "plan.direct_output_bytes")):
                print(line)
        expected = 0 if ref and stage == "optimizer" and not multi else 12
        if f"plan.optimizer.specialized={expected}\n" not in plan:
            raise RuntimeError("unexpected dispatch")
        if stage == "output" or multi:
            info = dict(line.split("=") for line in plan.splitlines() if line.startswith("plan."))
            if int(info["plan.optimizer.multi_output"]) != (4 if multi and not ref else 0):
                raise RuntimeError("unexpected multi-output dispatch")
            if info["plan.direct_output_bytes"] != ("0" if ref and not multi else info["plan.output_bytes"]):
                raise RuntimeError("unexpected direct output size")
    baseline = None
    for profile in (False, True):
        runs = {True: [], False: []}
        for i, ref in enumerate([True, False, False, True, True, False]):
            cmd = reference if ref else native
            path = tmp / f"{profile}-{i}.ckpt"
            if profile:
                log = invoke(cmd, "--profile", root, "mlp", 100, path)
                us = int(re.search(rf"profile\.{stage}_ns=(\d+)", log)[1]) / 100000
            else:
                log = invoke(cmd, root, "mlp", 1, "--stop-step", 100, "--save", path)
                us = float(re.search(r"seconds=(\S+)", log)[1]) * 10000
            data = path.read_bytes()
            if baseline is None:
                baseline = data
            if data != baseline or not data:
                raise RuntimeError(f"checkpoint mismatch {profile=} {ref=} {i=}")
            runs[ref].append(us)
        a, b = (statistics.median(runs[k]) for k in (True, False))
        label = stage if profile else "full_step"
        print(f"{label} us/step reference={a:.2f} native={b:.2f} speedup={a/b:.3f}x", flush=True)
    print(title, "100 steps 12 checkpoints BITWISE PASS")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("directory", type=Path, nargs="?", default=Path("models/mnist"))
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--backward-gemm", dest="stage", action="store_const", const="backward")
    mode.add_argument("--direct-outputs", dest="stage", action="store_const", const="output")
    mode.add_argument("--multi-output", dest="stage", action="store_const", const="multi")
    parser.set_defaults(stage="optimizer")
    args = parser.parse_args()
    directory = args.directory
    subprocess.run([sys.executable, "tools/prepare-mnist.py", str(directory)], check=True)
    with tempfile.TemporaryDirectory() as tmp:
        compare(directory, Path(tmp), args.stage)
