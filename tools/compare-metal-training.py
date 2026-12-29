"""Serial MNIST MLP comparison on the same Mac, including full optimizer state."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import resource
from statistics import median
import struct
import subprocess
import tempfile
from time import perf_counter


def expected_forward_tile(shape):
    batch, width = shape or (100, 128)
    return 1 if width == 128 and batch in (50, 100) else 2


def run(root, dest, mode, stop=None, resume=None, profile=False, epochs=5, resume_step=137, losses=None, model="mlp", metrics=None, shape=None, split_tile=None, automatic=False):
    batches = 60000 // shape[0] if shape else 600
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
        "optimizer": (4, 1, ""),
        "single": (4, 1, ""),
        "single1": (4, 1, ""),
        "single2": (4, 2, ""),
        "single4": (4, 4, ""),
        "strict": (4, 1, ""),
        "both2": (4, 2, ""),
        "scalar_check": (4, 1, "-scalar-check"),
        "gather": (4, 1, "-gather"),
        "postfix": (4, 1, "-postfix"),
    }[mode]
    if split_tile:
        if mode != "backward" or not profile or metrics is None:
            raise ValueError("split timing requires a hybrid profile")
        forward_tile = split_tile
    if automatic:
        if mode != "single":
            raise ValueError("automatic comparison requires single-command training")
        forward_tile = expected_forward_tile(shape)
    single = mode in ("single", "single1", "single2", "single4")
    optimizer = mode == "optimizer" or single
    backward = mode == "backward" or optimizer
    lookup = "indexed" if backward else mode
    table = {"calibrated": "silu.bin", "indexed": "silu-index.bin"}.get(lookup)
    mlp = "1" if table or mode == "full" else "strict" if mode == "strict" else "0"
    arena = mode == "arena" or mlp != "0"
    exe = "build/macos/train-mnist" + suffix
    cmd = [exe, str(root), model, str(epochs), "--save", str(dest)]
    if stop:
        cmd += ["--stop-step", str(stop)]
    if resume:
        cmd += ["--resume", str(resume)]
    if profile:
        cmd = [exe, "--profile-warm", str(root), model, str(batches), str(dest)]
    if shape:
        cmd[1:1] = ["--shape", *map(str, shape)]
    target = batches if profile else stop or epochs * batches
    print(f"mode={mode} step={target}", flush=True)
    before = resource.getrusage(resource.RUSAGE_CHILDREN)
    env = dict(os.environ, MT_TRAIN_METAL="1" if tile else "0",
               MT_TRAIN_ARENA="1" if arena else "0",
               MT_TRAIN_FULL_FORWARD=mlp,
               MT_TRAIN_SILU_TABLE=str(dest.parent / table) if table else "",
               MT_TRAIN_SINGLE="1" if single else "0",
               MT_TRAIN_OPTIMIZER="1" if optimizer else "0",
               MT_TRAIN_BACKWARD="1" if backward else "0",
               MT_TRAIN_LOG_TABLE=str(dest.parent / "log.bin") if backward else "",
               MT_TRAIN_TILE=str(tile),
               MT_TRAIN_PROFILE="split" if split_tile else "1" if profile else "0",
               MT_TRAIN_FORWARD="1" if forward_tile else "0",
               MT_TRAIN_FORWARD_TILE=str(forward_tile))
    if automatic:
        env.pop("MT_TRAIN_FORWARD_TILE")
    proc = subprocess.run(cmd + ["+RTS", "-H8M", "-RTS"], text=True, env=env,
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    after = resource.getrusage(resource.RUSAGE_CHILDREN)
    cpu_seconds = (after.ru_utime - before.ru_utime) + (after.ru_stime - before.ru_stime)
    print(f"process_cpu_seconds={cpu_seconds:.6f}", flush=True)
    out = proc.stdout
    print(out, end="", flush=True)
    proc.check_returncode()
    if shape and f"shape.batch={shape[0]} shape.hidden={shape[1]}\n" not in out:
        raise RuntimeError("unexpected training shape")
    if automatic or mode == "single1":
        selected = re.findall(r"^metal\.forward_tile=(\d+)$", out, re.M)
        if selected != [str(forward_tile)]:
            raise RuntimeError(f"expected forward tile {forward_tile}, got {selected}")
        if metrics is not None:
            metrics["forward_tile"] = int(selected[0])
    elif single and forward_tile > 1 and f"metal.forward_tile={forward_tile}\n" not in out:
        raise RuntimeError("unexpected single-command forward tile")
    gradient = "backward" if backward else "dw1"
    dispatch = re.findall(r"metal\.(dw1|backward)=completed tile=(\d+)", out)
    if dispatch != ([(gradient, str(tile))] if tile and not single else []):
        raise RuntimeError("unexpected GPU dispatch status")
    # The runtime reports only the first standalone forward per process.
    # In single mode this is the test-set pass after the training arena closes.
    forward = re.findall(r"metal\.forward=completed tile=(\d+)", out)
    evaluates = not profile and target == epochs * batches
    expected_forward = forward_tile and (not single or evaluates)
    if forward != ([str(forward_tile)] if expected_forward else []):
        raise RuntimeError("unexpected forward dispatch status")
    if single and evaluates:
        _, _, after_training = out.partition("metal.step steps=")
        evaluation, accuracy, _ = after_training.partition("correct=")
        if not accuracy or "metal.forward=completed" not in evaluation:
            raise RuntimeError("expected standalone forward only during test-set evaluation")
    direct = re.findall(r"^metal\.arena bytes=([1-9]\d*) direct_forward=(\d+) direct_dw1=(\d+)$", out, re.M)
    steps = str(target - (resume_step if resume else 0))
    full = re.findall(r"^metal\.mlp steps=(\d+) silu=(cpu|metal|calibrated|indexed)$", out, re.M)
    gradients = re.findall(r"^metal\.backward steps=(\d+)$", out, re.M)
    if gradients != ([steps] if backward else []):
        raise RuntimeError("unexpected Metal loss/backward count")
    updates = re.findall(r"^metal\.optimizer steps=(\d+)$", out, re.M)
    if updates != ([steps] if optimizer else []):
        raise RuntimeError("unexpected Metal optimizer count")
    combined = re.findall(r"^metal\.step steps=(\d+) commands=(\d+)$", out, re.M)
    if combined != ([(steps, steps)] if single else []):
        raise RuntimeError("unexpected single-step or command buffer count")
    activation = lookup if table else {"full": "metal", "strict": "cpu"}.get(mode)
    if full != ([(steps, activation)] if activation else []):
        raise RuntimeError("unexpected MLP forward count or SiLU backend")
    if arena:
        if len(direct) != 1 or direct[0][1:] != (steps, steps):
            raise RuntimeError("expected both Metal passes to use the arena on every training step")
    elif direct:
        raise RuntimeError("unexpected training arena")
    if profile:
        samples = batches - 20
        if f"profile.steps={samples}\n" not in out:
            raise RuntimeError("unexpected profile sample count")
        passes = sorted(re.findall(rf"^dispatch\.(\w+) samples={samples} ", out, re.M))
        expected = [gradient, "forward"] if tile else []
        if single:
            expected = ["step"]
        elif optimizer:
            expected.append("optimizer")
        if passes != expected:
            raise RuntimeError("missing dispatch samples")
        phases = {k: int(v) / (samples*1000) for k, v in re.findall(r"^profile\.(\w+)_ns=(\d+)$", out, re.M)}
        if metrics is not None:
            metrics.update(profile_metrics(out, phases, expected, samples))
            if split_tile:
                parts = re.findall(rf"^forward_parts samples={samples} gemm_us=(\S+) silu_us=(\S+) logits_us=(\S+)$", out, re.M)
                if len(parts) != 1:
                    raise RuntimeError("missing forward kernel samples")
                values = list(map(float, parts[0]))
                if min(values) <= 0 or abs(sum(values) - metrics["dispatch_us"]["forward"]["gpu"]) > 0.003:
                    raise RuntimeError("inconsistent forward GPU timestamps")
                metrics["forward_us"] = dict(zip(("gemm", "silu", "logits"), values))
            if direct:
                metrics["arena_bytes"] = int(direct[0][0])
        return phases
    if not re.search(rf"^saved_step={target}$", out, re.M):
        raise RuntimeError("missing checkpoint")
    restored = re.search(r"^restored_step=(\d+)$", out, re.M)
    if resume and (not restored or int(restored[1]) != resume_step):
        raise RuntimeError("restore failed")
    if losses is not None:
        losses.extend(re.findall(r"^epoch=(\d+) loss=(\S+)", out, re.M))
        first = resume_step // batches if resume else 0
        if [int(i) for i, _ in losses] != list(range(first+1, (target+batches-1)//batches+1)):
            raise RuntimeError("missing epoch losses")
    if not stop:
        durations = [float(t) for t in re.findall(r" seconds=(\S+)", out)]
        expected = epochs - (resume_step // batches if resume else 0)
        if len(durations) != expected or "accuracy_pct=" not in out:
            raise RuntimeError("incomplete training")
        if metrics is not None:
            correct = re.findall(r"^correct=(\d+)/10000 ", out, re.M)
            if len(correct) != 1 or not all(t > 0 for t in durations):
                raise RuntimeError("missing accuracy or invalid epoch time")
            metrics.update(correct=int(correct[0]), total=sum(durations))
        return median(durations[1:]), cpu_seconds


def profile_metrics(out, phases, expected, samples):
    if set(phases) != {"gather", "bind", "forward", "backward", "optimizer", "output", "check", "other"}:
        raise RuntimeError("incomplete phase timing")
    total = sum(phases.values())
    result = dict(samples=samples, phase_us=phases, profiled_step_us=total)
    if not expected:
        return result
    dispatch = {}
    for name, fields in re.findall(r"^dispatch\.(\w+) samples=\d+ (.+)$", out, re.M):
        dispatch[name] = {k: float(v) for k, v in re.findall(r"(\w+)_us=(\S+)", fields)}
    if sorted(dispatch) != sorted(expected) or any(d["gpu"] <= 0 for d in dispatch.values()):
        raise RuntimeError("missing GPU timestamps")
    gpu = sum(d["gpu"] for d in dispatch.values())
    wait = sum(d["commit_wait"] for d in dispatch.values())
    result.update(dispatch_us=dispatch, gpu_us=gpu, gpu_share_pct=100*gpu/total,
                  wait_minus_gpu_us=wait-gpu, outside_wait_us=total-wait)
    return result


def scale_training(root, tmp, parent, tiles=False, automatic=False):
    singles = ("single", "single2", "single4") if tiles else ("single",)
    if automatic:
        singles = ("single1", "single")
    modes = ("cpu", "backward") + singles
    parent.mkdir(parents=True, exist_ok=True)
    prefix = "mnist-auto-" if automatic else "mnist-tiles-" if tiles else "mnist-scale-"
    directory = Path(tempfile.mkdtemp(prefix=prefix, dir=parent))
    print(f"scaling_results={directory}", flush=True)
    rows = []
    for width in (128, 256, 512):
        for batch in (100, 50, 200):
            shape = batch, width
            steps = 60000 // batch
            print(f"hidden={width} batch={batch} steps_per_epoch={steps}", flush=True)
            profiles = {m: {} for m in modes}
            ref = tmp / f"h{width}-b{batch}-epoch1"
            run(root, ref, "cpu", stop=steps, shape=shape)
            for mode in modes:
                candidate = tmp / f"h{width}-b{batch}-{mode}-profile"
                run(root, candidate, mode, profile=True, shape=shape, metrics=profiles[mode],
                    automatic=automatic and mode == "single")
                compare(ref, candidate, f"profile step={steps} mode={mode}")
                candidate.unlink()
            if tiles:
                for tile in (1, 2, 4):
                    candidate = tmp / f"split-{tile}"
                    metrics = {}
                    run(root, candidate, "backward", profile=True, shape=shape,
                        metrics=metrics, split_tile=tile)
                    compare(ref, candidate, f"split forward tile={tile} step={steps}")
                    profiles[f"split{tile}"] = metrics
                    candidate.unlink()
            ref.unlink()

            ref = tmp / f"h{width}-b{batch}-cpu-0"
            trials = {m: [] for m in modes}
            for trial in range(4 if automatic else 3):
                order = modes[trial:] + modes[:trial]
                if tiles:
                    # Rotate all three forward kernels through each GPU trial position.
                    order = ("cpu", "backward") + singles[trial:] + singles[:trial]
                for mode in order:
                    losses, metrics = [], {}
                    first = trial == 0 and mode == "cpu"
                    path = tmp / f"h{width}-b{batch}-{mode}-{trial}"
                    seconds, cpu = run(root, path, mode, epochs=3, losses=losses,
                                       metrics=metrics, shape=shape, automatic=automatic and mode == "single")
                    result = [float(v) for _, v in losses], metrics["correct"]
                    if first:
                        reference = result
                    else:
                        compare(ref, path, f"step={3*steps} trial={trial+1} mode={mode}")
                        path.unlink()
                        if result != reference:
                            raise RuntimeError("loss history or accuracy mismatch")
                    trials[mode].append(dict(epoch_s=seconds, process_cpu_s=cpu))
            rates = {m: 60000/median(t["epoch_s"] for t in trials[m]) for m in modes}
            single = profiles["single"]
            row = dict(hidden=width, batch=batch, parameters=795*width+10,
                       steps_per_epoch=steps, epoch_losses=reference[0], correct=reference[1],
                       checkpoint_sha256=hashlib.sha256(ref.read_bytes()).hexdigest(),
                       trials=trials, profiles=profiles, images_s=rates,
                       cpu_speedup=rates["single"]/rates["cpu"],
                       hybrid_speedup=rates["single"]/rates["backward"],
                       single_step_us=1e6*batch/rates["single"])
            ref.unlink()
            if automatic:
                row["forward_tile"] = single["forward_tile"]
                row["auto_vs_tile1"] = rates["single"]/rates["single1"]
                print(f"hidden={width} batch={batch} auto_tile={row['forward_tile']} "
                      f"auto_vs_tile1={row['auto_vs_tile1']:.3f}x")
            if tiles:
                row["tile_speedup"] = {m: rates[m]/rates["single"] for m in singles}
                for tile, mode in zip((1, 2, 4), singles):
                    parts = profiles[f"split{tile}"]["forward_us"]
                    print(f"hidden={width} batch={batch} tile={tile} images_s={rates[mode]:.0f} "
                          f"vs_tile1={row['tile_speedup'][mode]:.3f}x "
                          f"step_gpu_us={profiles[mode]['gpu_us']:.3f} "
                          f"gemm_us={parts['gemm']:.3f} silu_us={parts['silu']:.3f} logits_us={parts['logits']:.3f}")
            rows.append(row)
            print(f"hidden={width} batch={batch} single={rates['single']:.0f} images/s "
                  f"cpu/single={row['cpu_speedup']:.3f}x hybrid/single={row['hybrid_speedup']:.3f}x "
                  f"gpu_share={single['gpu_share_pct']:.1f}% gpu_us={single['gpu_us']:.2f} "
                  f"wait_minus_gpu_us={single['wait_minus_gpu_us']:.2f}", flush=True)
            (directory / f"h{width}-b{batch}.json").write_text(json.dumps(row, indent=2, allow_nan=False) + "\n")
    for row in rows:
        baseline = next(r for r in rows if r["hidden"] == row["hidden"] and r["batch"] == 100)
        row["batch_vs_100"] = row["images_s"]["single"]/baseline["images_s"]["single"]
        baseline = next(r for r in rows if r["hidden"] == 128 and r["batch"] == row["batch"])
        row["step_vs_128"] = row["single_step_us"]/baseline["single_step_us"]
        print(f"hidden={row['hidden']} batch={row['batch']} throughput_vs_batch100={row['batch_vs_100']:.3f}x "
              f"step_time_vs_hidden128={row['step_vs_128']:.3f}x")
    (directory / "summary.json").write_text(json.dumps(rows, indent=2, allow_nan=False) + "\n")
    print(f"verified_scaling_summary={directory / 'summary.json'}", flush=True)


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


def accept_single(root, tmp, parent, auto_width=None):
    """Verify long runs and both directions of checkpoint interchange."""
    shape = (100, auto_width) if auto_width else None

    def train(mode, dest, epochs, source=None):
        losses, metrics = [], {}
        seconds, cpu = run(root, dest, mode, epochs=epochs, resume=source,
                           resume_step=3000, losses=losses, metrics=metrics, shape=shape,
                           automatic=bool(auto_width) and mode == "single")
        return (losses, metrics["correct"]), (seconds, metrics["total"], cpu)

    def verify(label, expected_path, actual_path, expected, actual):
        compare(expected_path, actual_path, label)
        if actual != expected:
            raise RuntimeError(f"{label} loss history or test accuracy mismatch")

    cpu5, single5 = tmp / "cpu5", tmp / "single5"
    reference5, _ = train("cpu", cpu5, 5)
    result5, _ = train("single", single5, 5)
    verify("step 3000", cpu5, single5, reference5, result5)

    modes = ("cpu", "backward", "single")
    times = {mode: [] for mode in modes}
    ref = tmp / "cpu10"
    for trial in range(len(modes)):
        for mode in modes[trial:] + modes[:trial]:
            path = tmp / f"{mode}-{trial}"
            result, timing = train(mode, path, 10)
            times[mode].append(timing)
            if trial == 0 and mode == "cpu":
                reference = result
                path.rename(ref)
                if reference[0][:5] != reference5[0]:
                    raise RuntimeError("uninterrupted CPU loss history changed")
            else:
                verify(f"step 6000 trial={trial+1} mode={mode}", ref, path, reference, result)

    tail = reference[0][5:], reference[1]
    for origin, source, mode in (("cpu", cpu5, "single"), ("single", single5, "cpu"),
                                 ("single", single5, "single")):
        resumed = tmp / f"resume-{origin}-{mode}"
        result, _ = train(mode, resumed, 10, source)
        verify(f"resume 3000 -> 6000 {origin} -> {mode}", ref, resumed, tail, result)

    summary = {
        "model": "MNIST MLP", "batch_size": 100, "trials": len(modes),
        "correct": {"3000": reference5[1], "6000": reference[1]},
        "epoch_losses": [float(loss) for _, loss in reference[0]],
        "checkpoints": {},
    }
    for i, label in enumerate(("epochs 2-10 median seconds", "10 epoch total seconds", "process CPU seconds")):
        values = {m: median(t[i] for t in times[m]) for m in modes}
        summary[label] = values
        print(label, *(f"{m}={v:.6f}" for m, v in values.items()))
        if i == 0:
            print("images/s", *(f"{m}={60000/v:.0f}" for m, v in values.items()))
            for m in modes[:-1]:
                print(f"{m}/single={values[m]/values['single']:.3f}x")

    # Keep calibration data temporary. Only publish verified Metal files.
    parent.mkdir(parents=True, exist_ok=True)
    prefix = "mnist-single-"
    if auto_width:
        summary.update(hidden=auto_width, forward_tile=expected_forward_tile(shape))
        prefix = f"mnist-auto-h{auto_width}-"
    run_dir = Path(tempfile.mkdtemp(prefix=prefix, dir=parent))
    first, final = run_dir / "epoch-05.bin", run_dir / "epoch-10.bin"
    for dest, src in ((first, single5), (final, tmp / "resume-single-single")):
        data = src.read_bytes()
        dest.write_bytes(data)
        compare(src, dest, f"published {dest.name}")
        summary["checkpoints"][dest.name] = {"bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()}
    (run_dir / "summary.json").write_text(json.dumps(summary, indent=2) + "\n")
    print(f"verified_checkpoints={first} {final}", flush=True)


def profile_training(root, tmp, modes=("cpu", "both", "both2")):
    ref, timed = tmp / "reference", tmp / "timed"
    run(root, ref, "cpu", 600)
    samples = {mode: [] for mode in modes}
    for trial in range(max(3, len(modes))):
        for mode in modes[trial:] + modes[:trial]:
            row = run(root, timed, mode, profile=True)
            compare(ref, timed, f"profile trial={trial+1} mode={mode}")
            timed.unlink()
            samples[mode].append(row)
    if "single" in modes:
        print("Single mode charges all GPU work to forward. Compare combined time.")
        phases = ("forward", "backward", "optimizer", "check")
        print("forward through check (excluding output) us/step",
              *(round(median(sum(row[k] for k in phases) for row in samples[m]), 2) for m in modes))
    elif "backward" in modes:
        print("The backward mode accounts for loss in backward. Compare combined times.")
        print("forward+backward us/step", *(round(median(row["forward"] + row["backward"]
              for row in samples[m]), 2) for m in modes))
    if "optimizer" in modes and "single" not in modes:
        print("optimizer+check us/step", *(round(median(row["optimizer"] + row["check"]
              for row in samples[m]), 2) for m in modes))
    print("median us/step", *modes)
    for phase in ("gather", "bind", "forward", "backward", "optimizer", "output", "check", "other"):
        print(phase, *(round(median(row[phase] for row in samples[m]), 2) for m in modes))


def main(root, tmp, modes):
    cpu, gpu, split = (tmp / name for name in ("cpu", "gpu", "split"))
    candidate = modes[-1]
    if candidate in ("optimizer", "single"):
        for step in (1, 613):
            reference, actual = [], []
            run(root, cpu, "cpu", step, losses=reference, model="mlp-adamw")
            run(root, gpu, candidate, step, losses=actual, model="mlp-adamw")
            if actual != reference:
                raise RuntimeError(f"AdamW step {step} reported losses differ")
            compare(cpu, gpu, f"AdamW step {step}")
        run(root, split, candidate, 137, model="mlp-adamw")
        run(root, split, candidate, 613, split, model="mlp-adamw")
        compare(gpu, split, "AdamW resume 137 -> 613")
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
    for trial in range(max(3, len(modes))):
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
    group.add_argument("--single", dest="modes", action="store_const",
                       const=("cpu", "backward", "optimizer", "single"),
                       help="compare CPU, hybrid, three commands and one command per training step")
    group.add_argument("--optimizer", dest="modes", action="store_const", const=("cpu", "backward", "optimizer"),
                       help="verify AdamW and compare CPU, Metal backward and GPU Adam with state checks")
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
    group.add_argument("--accept-auto", type=Path, metavar="DIR",
                       help="M13.10 verify automatic tiles, compare nine shapes and resume at two widths")
    group.add_argument("--forward-tiles", type=Path, metavar="DIR",
                       help="M13.9 profile forward kernels and compare single-command tiles 1, 2 and 4")
    group.add_argument("--scale", type=Path, metavar="DIR",
                       help="M13.8 serial CPU/hybrid/single shape sweep with verified profiles")
    group.add_argument("--accept-single", type=Path, metavar="DIR",
                       help="verify 10 epochs and CPU/Metal resume, benchmark and keep verified checkpoints")
    group.add_argument("--keep-checkpoints", type=Path, metavar="DIR",
                       help="verify 5 and 10 epochs and keep both checkpoints in a new directory")
    group.add_argument("--profile", action="store_true", help="profile 580 steps after 20 warmup steps")
    parser.set_defaults(modes=("cpu", "scalar", "tiled"))
    args = parser.parse_args()
    if args.accept_single or args.scale or args.forward_tiles or args.accept_auto:
        args.modes = ("cpu", "backward", "single")
    with tempfile.TemporaryDirectory() as directory:
        if any(m in args.modes for m in ("calibrated", "indexed", "backward")):
            start = perf_counter()
            paths = [Path(directory) / "silu.bin"]
            if "indexed" in args.modes or "backward" in args.modes:
                paths.append(Path(directory) / "silu-index.bin")
            if "backward" in args.modes:
                paths.append(Path(directory) / "log.bin")
            subprocess.run(["build/obj/metal/metal-training-test", "--calibrate", *paths], check=True)
            print(f"calibration_and_verification_seconds={perf_counter()-start:.3f}", flush=True)
        if args.accept_auto:
            scale_training(args.root, Path(directory), args.accept_auto, automatic=True)
            for width in (128, 256):
                accept_single(args.root, Path(directory), args.accept_auto, auto_width=width)
        elif args.scale or args.forward_tiles:
            scale_training(args.root, Path(directory), args.scale or args.forward_tiles,
                           tiles=args.forward_tiles is not None)
        elif args.accept_single:
            accept_single(args.root, Path(directory), args.accept_single)
        elif args.keep_checkpoints:
            train_and_keep(args.root, Path(directory), args.keep_checkpoints)
        elif args.profile:
            profile_training(args.root, Path(directory))
        else:
            main(args.root, Path(directory), args.modes)
            if args.modes[1] in ("scalar_check", "gather", "postfix") or args.modes[-1] in ("arena", "full", "strict", "calibrated", "indexed", "backward", "optimizer", "single"):
                profile_training(args.root, Path(directory), args.modes)
