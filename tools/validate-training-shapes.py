"""Check the prepared MLP schedules on Linux against ordinary CPU training."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile


def run(root, dest, batch, width, mode, step, resume=None, model="mlp", reject=False):
    cmd = ["build/train-mnist", "--shape", str(batch), str(width), str(root), model,
           "2", "--save", str(dest), "--stop-step", str(step)]
    if resume:
        cmd += ["--resume", str(resume)]
    arena = "0" if mode == "cpu" else "1"
    update = "1" if mode == "single" else "0"
    env = dict(os.environ, MT_TRAIN_TRACE="1", MT_TRAIN_ARENA=arena,
               MT_TRAIN_FULL_FORWARD=arena, MT_TRAIN_BACKWARD=arena,
               MT_TRAIN_SINGLE=update, MT_TRAIN_OPTIMIZER=update)
    proc = subprocess.run(cmd + ["+RTS", "-H8M", "-RTS"], env=env, text=True,
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    out = proc.stdout
    if reject:
        if not proc.returncode or "checkpoint I/O or validation failed" not in out:
            raise RuntimeError(out)
        return
    if proc.returncode or f"saved_step={step}\npaused" not in out:
        raise RuntimeError(out)
    if mode != "cpu" and f"training.schedule={mode}\n" not in out:
        raise RuntimeError(out)
    return dest.read_bytes()


def check(root, tmp):
    ref, candidate, split = (tmp / name for name in ("ref", "candidate", "split"))
    for b, h in ((64, 128), (100, 129)):
        invalid = subprocess.run(["build/train-mnist", "--shape", str(b), str(h), "--inspect", "mlp"],
                                 capture_output=True, text=True)
        if not invalid.returncode or "expected batch" not in invalid.stdout + invalid.stderr:
            raise RuntimeError("unsupported training shape accepted")
    for width in (128, 256, 512):
        for batch in (50, 100, 200):
            expected = run(root, ref, batch, width, "cpu", 23)
            for mode in ("backward", "single"):
                if run(root, candidate, batch, width, mode, 23) != expected:
                    raise RuntimeError(f"{batch}x{width} {mode} mismatch")
            print(f"batch={batch} hidden={width} step=23 backward/single BITWISE PASS")
    for b, h in ((100, 512), (200, 128)):
        run(root, candidate, b, h, "cpu", 24, ref, reject=True)
    for model in ("mlp", "mlp-adamw"):
        expected = run(root, ref, 200, 512, "cpu", 303, model=model)
        for first, last in (("cpu", "single"), ("single", "cpu")):
            run(root, split, 200, 512, first, 137, model=model)
            if run(root, candidate, 200, 512, last, 303, split, model) != expected:
                raise RuntimeError(f"{model} {first} to {last} resume mismatch")
        print(f"{model} batch=200 hidden=512 resume 137 -> 303 BITWISE PASS")


if __name__ == "__main__":
    directory = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("models/mnist")
    subprocess.run([sys.executable, "tools/prepare-mnist.py", str(directory)], check=True)
    with tempfile.TemporaryDirectory() as folder:
        check(directory, Path(folder))
