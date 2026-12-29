"""Paired CPU optimizer benchmarks with exact checkpoint comparison."""
import re
import statistics
import subprocess
import sys
import tempfile
from pathlib import Path


def invoke(ref, *args):
    cmd = ["build/train-mnist"] + (["--reference"] if ref else [])
    return subprocess.check_output(cmd + list(map(str, args)) + ["+RTS", "-H8M", "-RTS"], text=True)


def compare(root, tmp):
    for ref in (True, False):
        plan = invoke(ref, "--inspect", "mlp")
        print("reference" if ref else "native")
        for line in plan.splitlines():
            if line.startswith(("plan.optimizer.", "plan.arena_bytes")):
                print(line)
        if f"plan.optimizer.specialized={0 if ref else 12}\n" not in plan:
            raise RuntimeError("unexpected dispatch")
    baseline = None
    for profile in (False, True):
        runs = {True: [], False: []}
        for i, ref in enumerate([True, False, False, True, True, False]):
            path = tmp / f"{profile}-{i}.ckpt"
            if profile:
                log = invoke(ref, "--profile", root, "mlp", 100, path)
                us = int(re.search(r"profile.optimizer_ns=(\d+)", log)[1]) / 100000
            else:
                log = invoke(ref, root, "mlp", 1, "--stop-step", 100, "--save", path)
                us = float(re.search(r"seconds=(\S+)", log)[1]) * 10000
            data = path.read_bytes()
            if baseline is None:
                baseline = data
            if data != baseline or not data:
                raise RuntimeError(f"checkpoint mismatch {profile=} {ref=} {i=}")
            runs[ref].append(us)
        a, b = (statistics.median(runs[k]) for k in (True, False))
        label = "optimizer" if profile else "full_step"
        print(f"{label} us/step reference={a:.2f} native={b:.2f} speedup={a/b:.3f}x", flush=True)
    print("Adam 100 steps 12 checkpoints BITWISE PASS")


if __name__ == "__main__":
    directory = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("models/mnist")
    subprocess.run([sys.executable, "tools/prepare-mnist.py", str(directory)], check=True)
    with tempfile.TemporaryDirectory() as tmp:
        compare(directory, Path(tmp))
