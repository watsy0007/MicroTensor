"""Serial MNIST MLP comparison on the same Mac, including full optimizer state."""
import argparse
import os
from pathlib import Path
import re
import resource
from statistics import median
import struct
import subprocess
import tempfile
from time import perf_counter


def run(root, dest, mode, stop=None, resume=None, profile=False, epochs=5, resume_step=137, losses=None):
    tile, forward_tile, suffix = {
        "cpu": (0, 0, ""),
        "scalar": (1, 0, ""),
        "tiled": (4, 0, ""),
        "both": (4, 1, ""),
        "arena": (4, 1, ""),
        "full": (4, 1, ""),
        "calibrated": (4, 1, ""),
        "indexed": (4, 1, ""),
        "backward": (4, 1, ""),
        "strict": (4, 1, ""),
        "both2": (4, 2, ""),
        "scalar_check": (4, 1, "-scalar-check"),
        "gather": (4, 1, "-gather"),
        "postfix": (4, 1, "-postfix"),
    }[mode]
    backward = mode == "backward"
    lookup = "indexed" if backward else mode
    table = {"calibrated": "silu.bin", "indexed": "silu-index.bin"}.get(lookup)
    mlp = "1" if table or mode == "full" else "strict" if mode == "strict" else "0"
    arena = mode == "arena" or mlp != "0"
    exe = "build/macos/train-mnist" + suffix
    cmd = [exe, str(root), "mlp", str(epochs), "--save", str(dest)]
    if stop:
        cmd += ["--stop-step", str(stop)]
    if resume:
        cmd += ["--resume", str(resume)]
    if profile:
        cmd = [exe, "--profile-warm", str(root), "mlp", "600", str(dest)]
    target = 600 if profile else stop or epochs * 600
    print(f"mode={mode} step={target}", flush=True)
    before = resource.getrusage(resource.RUSAGE_CHILDREN)
    proc = subprocess.run(cmd + ["+RTS", "-H8M", "-RTS"], text=True,
                          env=dict(os.environ, MT_TRAIN_METAL="1" if tile else "0",
                                   MT_TRAIN_ARENA="1" if arena else "0",
                                   MT_TRAIN_FULL_FORWARD=mlp,
                                   MT_TRAIN_SILU_TABLE=str(dest.parent / table) if table else "",
                                   MT_TRAIN_BACKWARD="1" if backward else "0",
                                   MT_TRAIN_LOG_TABLE=str(dest.parent / "log.bin") if backward else "",
                                   MT_TRAIN_TILE=str(tile),
                                   MT_TRAIN_PROFILE="1" if profile else "0",
                                   MT_TRAIN_FORWARD="1" if forward_tile else "0",
                                   MT_TRAIN_FORWARD_TILE=str(forward_tile)),
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    after = resource.getrusage(resource.RUSAGE_CHILDREN)
    cpu_seconds = (after.ru_utime - before.ru_utime) + (after.ru_stime - before.ru_stime)
    print(f"process_cpu_seconds={cpu_seconds:.6f}", flush=True)
    out = proc.stdout
    print(out, end="", flush=True)
    proc.check_returncode()
    gradient = "backward" if backward else "dw1"
    dispatch = re.findall(r"metal\.(dw1|backward)=completed tile=(\d+)", out)
    if dispatch != ([(gradient, str(tile))] if tile else []):
        raise RuntimeError("unexpected GPU dispatch status")
    forward = re.findall(r"metal.forward=completed tile=(\d+)", out)
    if forward != ([str(forward_tile)] if forward_tile else []):
        raise RuntimeError("unexpected forward dispatch status")
    direct = re.findall(r"^metal\.arena bytes=([1-9]\d*) direct_forward=(\d+) direct_dw1=(\d+)$", out, re.M)
    steps = str(target - (resume_step if resume else 0))
    full = re.findall(r"^metal\.mlp steps=(\d+) silu=(cpu|metal|calibrated|indexed)$", out, re.M)
    gradients = re.findall(r"^metal\.backward steps=(\d+)$", out, re.M)
    if gradients != ([steps] if backward else []):
        raise RuntimeError("unexpected Metal loss/backward count")
    activation = lookup if table else {"full": "metal", "strict": "cpu"}.get(mode)
    if full != ([(steps, activation)] if activation else []):
        raise RuntimeError("unexpected MLP forward count or SiLU backend")
    if arena:
        if len(direct) != 1 or direct[0][1:] != (steps, steps):
            raise RuntimeError("expected both Metal passes to use the arena on every training step")
    elif direct:
        raise RuntimeError("unexpected training arena")
    if profile:
        if "profile.steps=580\n" not in out:
            raise RuntimeError("unexpected profile sample count")
        passes = sorted(re.findall(r"^dispatch\.(\w+) samples=580 ", out, re.M))
        if passes != ([gradient, "forward"] if tile else []):
            raise RuntimeError("missing dispatch samples")
        return {k: int(v) / 580000 for k, v in re.findall(r"^profile\.(\w+)_ns=(\d+)$", out, re.M)}
    if not re.search(rf"^saved_step={target}$", out, re.M):
        raise RuntimeError("missing checkpoint")
    restored = re.search(r"^restored_step=(\d+)$", out, re.M)
    if resume and (not restored or int(restored[1]) != resume_step):
        raise RuntimeError("restore failed")
    if losses is not None:
        losses.extend(re.findall(r"^epoch=(\d+) loss=(\S+)", out, re.M))
        if len(losses) != (target+599)//600:
            raise RuntimeError("missing epoch losses")
    if not stop:
        durations = [float(t) for t in re.findall(r" seconds=(\S+)", out)]
        expected = epochs - (resume_step // 600 if resume else 0)
        if len(durations) != expected or "accuracy_pct=" not in out:
            raise RuntimeError("incomplete training")
        return median(durations[1:]), cpu_seconds


def compare(cpu, gpu, name):
    a, b = cpu.read_bytes(), gpu.read_bytes()
    if a != b:
        offset = next((i for i, (x, y) in enumerate(zip(a, b)) if x != y), min(len(a), len(b)))
        if len(a) == len(b) and a[:8] == b"MTTRN01\0" and len(a) >= 32:
            start = 24 + struct.unpack_from("<Q", a, 16)[0]
            if start <= offset < len(a) - 8 and a[:start] == b[:start]:
                index = (offset - start) // 4
                pos = start + 4 * index
                left, right = (struct.unpack_from("<f", data, pos)[0] for data in (a,b))
                print(f"first differing FP32 slot={index} reference={left:.9g} candidate={right:.9g} "
                      f"abs={abs(left-right):.9g}", flush=True)
        raise RuntimeError(f"{name} mismatch at byte {offset}, lengths {len(a)} and {len(b)}")
    print(f"{name} BITWISE PASS ({len(a)} bytes)", flush=True)


def train_and_keep(root, tmp, parent):
    # Publish only checkpoints that match an independent, uninterrupted run.
    parent.mkdir(parents=True, exist_ok=True)
    run_dir = Path(tempfile.mkdtemp(prefix="mnist-mlp-", dir=parent))
    print(f"checkpoint_dir={run_dir}", flush=True)
    ref, direct = tmp / "cpu", tmp / "direct"
    first, final = run_dir / "epoch-05.bin", run_dir / "epoch-10.bin"
    run(root, ref, "cpu")
    run(root, direct, "both")
    compare(ref, direct, "epoch 5 CPU vs Metal")
    first.write_bytes(direct.read_bytes())
    run(root, ref, "cpu", epochs=10)
    run(root, direct, "both", epochs=10)
    compare(ref, direct, "epoch 10 CPU vs Metal")
    resumed = tmp / "resumed"
    run(root, resumed, "both", resume=first, epochs=10, resume_step=3000)
    compare(direct, resumed, "Metal resume 3000 -> 6000")
    final.write_bytes(resumed.read_bytes())
    print(f"verified_checkpoints={first} {final}", flush=True)


def profile_training(root, tmp, modes=("cpu", "both", "both2")):
    ref, timed = tmp / "reference", tmp / "timed"
    run(root, ref, "cpu", 600)
    samples = {mode: [] for mode in modes}
    for trial in range(3):
        for mode in modes[trial:] + modes[:trial]:
            row = run(root, timed, mode, profile=True)
            compare(ref, timed, f"profile trial={trial+1} mode={mode}")
            timed.unlink()
            samples[mode].append(row)
    if "backward" in modes:
        print("The backward mode accounts for loss in backward. Compare combined times.")
        print("forward+backward us/step", *(round(median(row["forward"] + row["backward"]
              for row in samples[m]), 2) for m in modes))
    print("median us/step", *modes)
    for phase in ("gather", "bind", "forward", "backward", "optimizer", "output", "check", "other"):
        print(phase, *(round(median(row[phase] for row in samples[m]), 2) for m in modes))


def main(root, tmp, modes):
    cpu, gpu, split = (tmp / name for name in ("cpu", "gpu", "split"))
    candidate = modes[-1]
    for step in (1, 613):
        reference, actual = [], []
        run(root, cpu, "cpu", step, losses=reference)
        run(root, gpu, candidate, step, losses=actual)
        if actual != reference:
            raise RuntimeError(f"step {step} reported losses differ: {reference} vs {actual}")
        try:
            compare(cpu, gpu, f"step {step}")
        except RuntimeError as error:
            if candidate != "full":
                raise
            raise SystemExit(f"{error}. Full Metal forward failed bitwise validation. "
                             "Check mlp.exp and mlp.hidden, then run --strict-forward "
                             "to test Metal projections with CPU SiLU.") from None
    run(root, split, candidate, 137)
    run(root, split, candidate, 613, split)
    compare(gpu, split, "Metal resume 137 -> 613")
    # Rotate order to distribute warm-up and thermal effects across paths.
    times = {mode: [] for mode in modes}
    for trial in range(3):
        for mode in modes[trial:] + modes[:trial]:
            path = cpu if trial == 0 and mode == "cpu" else gpu
            actual = []
            times[mode].append(run(root, path, mode, losses=actual))
            if path == cpu:
                reference = actual
            elif actual != reference:
                raise RuntimeError(f"{mode} reported losses differ: {reference} vs {actual}")
            if path != cpu:
                compare(cpu, path, f"step 3000 trial={trial+1} mode={mode}")
    results = {mode: median(t for t, _ in times[mode]) for mode in modes}
    print("median process CPU seconds", *(f"{m}={median(c for _, c in times[m]):.6f}" for m in modes))
    print("epochs 2-5 median seconds", *(f"{k}={v:.6f}" for k, v in results.items()))
    for baseline in modes[:-1]:
        print(f"{baseline}/{candidate}={results[baseline]/results[candidate]:.3f}x")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("root", nargs="?", type=Path, default=Path("models/mnist"))
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--backward", dest="modes", action="store_const", const=("cpu", "indexed", "backward"),
                       help="compare CPU, indexed Metal forward and Metal loss plus full backward")
    group.add_argument("--indexed-forward", dest="modes", action="store_const", const=("cpu", "calibrated", "indexed"),
                       help="verify and compare flat and indexed Metal SiLU correction tables against CPU")
    group.add_argument("--calibrated-forward", dest="modes", action="store_const", const=("cpu", "arena", "calibrated"),
                       help="calibrate Metal SiLU against host expf and division, verify, then time full GPU forward")
    group.add_argument("--strict-forward", dest="modes", action="store_const", const=("cpu", "arena", "strict"),
                       help="compare CPU, first-layer arena and two Metal projections with CPU SiLU")
    group.add_argument("--full-forward", dest="modes", action="store_const", const=("cpu", "arena", "full"),
                       help="diagnose full GPU forward parity (Metal exp differs on M5, use --strict-forward for CPU SiLU)")
    group.add_argument("--arena", dest="modes", action="store_const", const=("cpu", "both", "arena"),
                       help="compare CPU, staged Metal and shared arena, then profile all three")
    group.add_argument("--forward", dest="modes", action="store_const", const=("cpu", "tiled", "both"),
                        help="compare CPU, tiled backward, and tiled backward with Metal forward")
    group.add_argument("--forward-tile", dest="modes", action="store_const", const=("cpu", "both", "both2"),
                       help="compare CPU and Metal forward tiles 1 and 2 with tiled backward")
    group.add_argument("--finite", dest="modes", action="store_const", const=("cpu", "scalar_check", "both"),
                       help="compare scalar and NEON state checks, then profile both")
    group.add_argument("--adam", dest="modes", action="store_const", const=("cpu", "gather", "both"),
                       help="compare Adam gradient gathers and register transposes, then profile both")
    group.add_argument("--fusion", dest="modes", action="store_const", const=("cpu", "postfix", "both"),
                       help="compare interpreted and specialized training expressions, then profile both")
    group.add_argument("--keep-checkpoints", type=Path, metavar="DIR",
                       help="verify 5 and 10 epochs and keep both checkpoints in a new directory")
    group.add_argument("--profile", action="store_true", help="profile 580 steps after 20 warmup steps")
    parser.set_defaults(modes=("cpu", "scalar", "tiled"))
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as directory:
        if "calibrated" in args.modes or "indexed" in args.modes:
            start = perf_counter()
            paths = [Path(directory) / "silu.bin"]
            if "indexed" in args.modes:
                paths.append(Path(directory) / "silu-index.bin")
            if "backward" in args.modes:
                paths.append(Path(directory) / "log.bin")
            subprocess.run(["build/obj/metal/metal-training-test", "--calibrate", *paths], check=True)
            print(f"calibration_and_verification_seconds={perf_counter()-start:.3f}", flush=True)
        if args.keep_checkpoints:
            train_and_keep(args.root, Path(directory), args.keep_checkpoints)
        elif args.profile:
            profile_training(args.root, Path(directory))
        else:
            main(args.root, Path(directory), args.modes)
            if args.modes[1] in ("scalar_check", "gather", "postfix") or args.modes[-1] in ("arena", "full", "strict", "calibrated", "indexed", "backward"):
                profile_training(args.root, Path(directory), args.modes)
