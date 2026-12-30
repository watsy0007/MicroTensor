"""Compare CPU, single-product, grouped, mixed and fused Metal LM training serially."""
import hashlib
import os
from pathlib import Path
import re
from statistics import median
import subprocess
import tempfile

EXE = "build/macos/train-lm"
PRESETS = ("tiny", "wide", "deep", "long", "batch", "scale")


def train(name, dest, mode, steps, resume=None, start=0):
    env = {k: v for k, v in os.environ.items() if not k.startswith("MT_")}
    metal = mode in ("metal", "grouped", "mixed", "fused")
    env.update(MT_TRAIN_ARENA="0" if mode == "cpu" else "1",
               MT_TRAIN_MATMUL="1" if metal else "0",
               MT_TRAIN_GROUP={"grouped": "1", "mixed": "mixed", "fused": "fused"}.get(mode, "0"))
    args = [EXE, "examples/the-bell.txt", str(steps), "--preset", name, "--save", dest]
    if resume:
        args += ["--resume", resume]
    proc = subprocess.run(args, env=env, text=True, capture_output=True)
    if proc.returncode or not proc.stdout.endswith(f"saved_step={steps}\n"):
        raise RuntimeError(f"{name} {mode} training failed\n{proc.stderr}\n{proc.stdout[-500:]}")
    if resume and f"restored_step={start}\n" not in proc.stdout:
        raise RuntimeError(f"{name} did not restore step {start}")
    # Each layer has 7 projections, 2 attention products and 4 RoPE
    # products including backward. The tied output adds 3 dense products.
    layers = 4 if name == "deep" else 2
    counts = (21*layers+3, 6*layers, 4*layers)
    if mode == "fused":
        counts = (25*layers+3, 6*layers, 0)
    actual = re.findall(r"^metal\.matmul dense=(\d+) batched=(\d+) host=(\d+)$", proc.stderr, re.M)
    expected = [tuple(str(n*(steps-start)) for n in counts)] if metal else []
    if actual != expected:
        raise RuntimeError(f"{name} {mode} dispatch {actual} != {expected}\n{proc.stderr}")
    groups = 10*layers+1 if mode == "grouped" else 0
    commands = counts[0]+counts[1]-groups
    op_counts = ()
    if mode == "mixed":
        groups = 9*layers+1
        commands = groups + (counts[0]+counts[1] - (24*layers+2))
        op_counts = (3*layers, layers, 3*layers)
    elif mode == "fused":
        groups = 7*layers+1
        commands = groups + (counts[0]+counts[1] - (30*layers+2))
        op_counts = (7*layers, layers, 5*layers)
    fused = re.findall(r"^metal\.fused expressions=(\d+)$", proc.stderr, re.M)
    expected = [str(4*layers*(steps-start))] if mode == "fused" else []
    if fused != expected:
        raise RuntimeError(f"{name} {mode} fused expressions {fused} != {expected}")
    ops = re.findall(r"^metal\.ops copies=(\d+) sums=(\d+) elementwise=(\d+)$", proc.stderr, re.M)
    expected = [tuple(str(n*(steps-start)) for n in op_counts)] if op_counts else []
    if ops != expected:
        raise RuntimeError(f"{name} {mode} mixed operations {ops} != {expected}")
    submissions = re.findall(r"^metal\.submissions commands=(\d+) groups=(\d+)$", proc.stderr, re.M)
    expected = [(str(commands*(steps-start)), str(groups*(steps-start)))] if metal else []
    if submissions != expected:
        raise RuntimeError(f"{name} {mode} submission counts {submissions} != {expected}")
    losses = re.findall(r"^step=\d+ (?:train|val)_loss=\S+", proc.stdout, re.M)
    if not losses or not losses[-1].startswith(f"step={steps} val_loss="):
        raise RuntimeError(f"{name} {mode} missing validation")
    if mode == "fused" and steps == 3:
        arena, = re.findall(r"^metal\.arena bytes=(\d+) ", proc.stderr, re.M)
        if not int(arena) or int(arena) % 256:
            raise RuntimeError(f"{name} invalid shared arena size {arena}")
        print(f"{name} per step dense={counts[0]} batched={counts[1]} host={counts[2]} arena_bytes={arena} "
              f"commands={27*layers+3}->{17*layers+2}->{12*layers+2}->{commands} fused_groups={groups}")
    return dest.read_bytes(), losses, proc.stdout


def compare(name, root):
    cpu, hybrid, partial = (root / f"{name}-{k}" for k in ("cpu", "metal", "partial"))
    reference, losses, _ = train(name, cpu, "cpu", 3)
    for mode in ("packed", "metal", "grouped", "mixed", "fused"):
        data, values, _ = train(name, hybrid, mode, 3)
        if data != reference or values != losses:
            raise RuntimeError(f"{name} {mode} loss or checkpoint mismatch")
    print(f"{name} step 3 CPU/packed/Metal/grouped/mixed/fused BITWISE PASS", flush=True)
    if name not in ("tiny", "long", "scale"):
        return
    modes = ("cpu", "metal", "grouped", "mixed", "fused")
    times = {mode: [] for mode in modes}
    rates = {mode: [] for mode in modes}
    reference = None
    for trial in range(len(modes)):
        for mode in modes[trial:] + modes[:trial]:
            data, values, log = train(name, cpu if mode == "cpu" else hybrid, mode, 100)
            if reference is None:
                reference = data, values
            if (data, values) != reference:
                raise RuntimeError(f"{name} {mode} trial {trial+1} mismatch")
            # Normal training reports 50-step blocks. Exclude warmup and validation.
            (rate, ns), = re.findall(r"^step=100 .* tokens_s=(\S+) train_ns=(\d+)$", log, re.M)
            times[mode].append(int(ns)/50000)
            rates[mode].append(float(rate))
    for first, last in [(a,b) for m in modes[1:] for a,b in (("cpu",m),(m,"cpu"))]:
        train(name, partial, first, 37)
        data, _, _ = train(name, hybrid, last, 100, partial, 37)
        if data != reference[0]:
            raise RuntimeError(f"{name} {first} -> {last} checkpoint mismatch")
    cpu_us, fused_us = median(times["cpu"]), median(times["fused"])
    print(f"{name} step 100 x {len(modes)} trials + CPU/Metal/grouped/mixed/fused resume 37 -> 100 BITWISE PASS "
          f"cpu_us={cpu_us:.2f} hybrid_us={median(times['metal']):.2f} "
          f"grouped_us={median(times['grouped']):.2f} mixed_us={median(times['mixed']):.2f} "
          f"fused_us={fused_us:.2f} cpu_over_fused={cpu_us/fused_us:.3f}x "
          f"cpu_tokens_s={median(rates['cpu']):.0f} fused_tokens_s={median(rates['fused']):.0f} "
          f"mixed_over_fused={median(times['mixed'])/fused_us:.3f}x "
          f"grouped_over_mixed={median(times['grouped'])/median(times['mixed']):.3f}x "
          f"sha256={hashlib.sha256(reference[0]).hexdigest()}", flush=True)


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as directory:
        for preset in PRESETS:
            compare(preset, Path(directory))
