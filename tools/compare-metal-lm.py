"""Compare CPU and Metal LM training schedules serially."""
import argparse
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
    adaptive = mode == "adaptive"
    tiled = mode in ("tiled", "adaptive")
    fused_schedule = tiled or mode == "fused"
    metal = mode not in ("cpu", "packed")
    group = {"grouped": "1", "mixed": "mixed", "fused": "fused", "tiled": "fused", "adaptive": "adaptive"}
    env.update(MT_TRAIN_ARENA="0" if mode == "cpu" else "1",
               MT_TRAIN_MATMUL="1" if metal else "0",
               MT_TRAIN_GROUP=group.get(mode, "0"))
    if tiled:
        env["MT_TRAIN_MATMUL_TILE"] = "2"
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
    if fused_schedule:
        counts = (25*layers+3, 6*layers, 0)
    if adaptive:
        counts = (48, 12, 5) if name == "scale" else (0, 0, sum(counts))
    actual = re.findall(r"^metal\.matmul dense=(\d+) batched=(\d+) host=(\d+)$", proc.stderr, re.M)
    expected = [tuple(str(n*(steps-start)) for n in counts)] if metal else []
    if actual != expected:
        raise RuntimeError(f"{name} {mode} dispatch {actual} != {expected}\n{proc.stderr}")
    # Only scale has M, N and K >= 64 for the seven projections per layer.
    tiles = re.findall(r"^metal\.tile2 products=(\d+)$", proc.stderr, re.M)
    tile_count = 20*layers if adaptive else 21*layers
    expected = [str(tile_count*(steps-start))] if tiled and name == "scale" else []
    if tiles != expected:
        raise RuntimeError(f"{name} tile2 products {tiles} != {expected}")
    groups = 10*layers+1 if mode == "grouped" else 0
    commands = counts[0]+counts[1]-groups
    op_counts = ()
    if mode == "mixed":
        groups = 9*layers+1
        commands = groups + (counts[0]+counts[1] - (24*layers+2))
        op_counts = (3*layers, layers, 3*layers)
    elif adaptive:
        groups = commands = 14 if name == "scale" else 0
        op_counts = (14, 2, 10) if groups else ()
    elif fused_schedule:
        groups = 7*layers+1
        commands = groups + (counts[0]+counts[1] - (30*layers+2))
        op_counts = (7*layers, layers, 5*layers)
    fused = re.findall(r"^metal\.fused expressions=(\d+)$", proc.stderr, re.M)
    expected = [str(4*layers*(steps-start))] if fused_schedule and groups else []
    if fused != expected:
        raise RuntimeError(f"{name} {mode} fused expressions {fused} != {expected}")
    ops = re.findall(r"^metal\.ops copies=(\d+) sums=(\d+) elementwise=(\d+)$", proc.stderr, re.M)
    expected = [tuple(str(n*(steps-start)) for n in op_counts)] if op_counts else []
    if ops != expected:
        raise RuntimeError(f"{name} {mode} mixed operations {ops} != {expected}")
    submissions = re.findall(r"^metal\.submissions commands=(\d+) groups=(\d+)$", proc.stderr, re.M)
    expected = [(str(commands*(steps-start)), str(groups*(steps-start)))] if metal and commands else []
    if submissions != expected:
        raise RuntimeError(f"{name} {mode} submission counts {submissions} != {expected}")
    losses = re.findall(r"^step=\d+ (?:train|val)_loss=\S+", proc.stdout, re.M)
    if not losses or not losses[-1].startswith(f"step={steps} val_loss="):
        raise RuntimeError(f"{name} {mode} missing validation")
    if adaptive and steps == 3:
        print(f"{name} adaptive per step GPU={sum(counts[:2])} host={counts[2]} commands={commands}")
    elif tiled and steps == 3:
        products = int(tiles[0]) // steps if tiles else 0
        print(f"{name} per step tile2_products={products}")
    elif mode == "fused" and steps == 3:
        arena, = re.findall(r"^metal\.arena bytes=(\d+) ", proc.stderr, re.M)
        if not int(arena) or int(arena) % 256:
            raise RuntimeError(f"{name} invalid shared arena size {arena}")
        print(f"{name} per step dense={counts[0]} batched={counts[1]} host={counts[2]} arena_bytes={arena} "
              f"commands={27*layers+3}->{17*layers+2}->{12*layers+2}->{commands} fused_groups={groups}")
    return dest.read_bytes(), losses, proc.stdout


def compare(name, root, tiles=False, adaptive=False):
    cpu, hybrid, partial = (root / f"{name}-{k}" for k in ("cpu", "metal", "partial"))
    reference, losses, _ = train(name, cpu, "cpu", 3)
    modes = ("cpu", "fused", "tiled") if tiles else ("cpu", "metal", "grouped", "mixed", "fused")
    if adaptive:
        modes = ("cpu", "tiled", "adaptive")
    label = "/".join(modes)
    for mode in ("packed", *modes[1:]):
        data, values, _ = train(name, hybrid, mode, 3)
        if data != reference or values != losses:
            raise RuntimeError(f"{name} {mode} loss or checkpoint mismatch")
    print(f"{name} step 3 packed/{label} BITWISE PASS", flush=True)
    timed = ("scale",) if tiles else ("tiny", "long", "scale")
    if name not in timed:
        return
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
    us = {mode: median(times[mode]) for mode in modes}
    if adaptive:
        ratios = (("tiled", "adaptive"), ("cpu", "adaptive"))
    elif tiles:
        ratios = (("cpu", "fused"), ("fused", "tiled"), ("cpu", "tiled"))
    else:
        ratios = (("cpu", "fused"), ("mixed", "fused"), ("grouped", "mixed"))
    summary = []
    for mode in modes:
        key = "hybrid" if mode == "metal" else mode
        summary.extend([f"{key}_us={us[mode]:.2f}", f"{key}_tokens_s={median(rates[mode]):.0f}"])
    summary.extend(f"{a}_over_{b}={us[a]/us[b]:.3f}x" for a, b in ratios)
    print(f"{name} step 100 x {len(modes)} trials + {label} resume 37 -> 100 BITWISE PASS "
          f"{' '.join(summary)} "
          f"sha256={hashlib.sha256(reference[0]).hexdigest()}", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    suite = parser.add_mutually_exclusive_group()
    suite.add_argument("--adaptive", action="store_true", help="compare CPU, tiled and adaptive dispatch")
    suite.add_argument("--tiles", action="store_true", help="compare fused 1x1 and 2x2 kernels against CPU")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as directory:
        for preset in PRESETS:
            compare(preset, Path(directory), args.tiles, args.adaptive)
