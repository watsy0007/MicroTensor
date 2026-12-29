"""Compare timed and untimed training with the same data and initial state."""
import argparse
import statistics
import subprocess
import sys
import tempfile
from pathlib import Path

PHASES = ("forward", "backward", "optimizer")
TIMERS = ("gather", "bind", *PHASES, "output", "check", "other")


def invoke(*args):
    cmd = ["build/train-mnist", *map(str, args), "+RTS", "-H8M", "-RTS"]
    return subprocess.check_output(cmd, text=True)


def metrics(output, prefix):
    return {line[len(prefix):].split("=")[0]: int(line.split("=")[1])
            for line in output.splitlines() if line.startswith(prefix)}


def inspect(model):
    raw = invoke("--inspect", model)
    info = metrics(raw, "plan.")
    print(raw, end="")
    expected = {"linear": (7850, 0, 784000, 784000),
                "mlp": (101770, 203542, 10163200, 10291200)}
    actual = tuple(info[k] for k in ("parameters", "slots", "forward.macs", "backward.macs"))
    if actual != expected[model] or info["optimizer.macs"] != 0:
        raise ValueError(f"unexpected model dimensions {actual}")
    for stage in PHASES:
        nodes, unique, commands, kernels = (info[stage + "." + k] for k in
                                             ("nodes", "unique", "commands", "kernels"))
        if not nodes >= unique >= commands >= kernels > 0:
            raise ValueError(f"inconsistent counts for {stage}")
    if not (info["peak_live_bytes"] <= info["arena_bytes"] <= info["materialized_bytes"]
            and info["direct_output_bytes"] == info["output_bytes"] == info["bank_bytes"] + 4
            and sum(info[s + ".written_bytes"] for s in PHASES) == info["materialized_bytes"]):
        raise ValueError("inconsistent storage totals")


def benchmark(model, args, tmp):
    inspect(model)
    n = args.steps
    ref, timed = tmp / "reference", tmp / "profile"
    baseline = invoke(args.directory, model, 1, "--stop-step", n, "--save", ref)
    if f"saved_step={n}\n" not in baseline:
        raise ValueError("missing baseline checkpoint")
    samples = []
    for _ in range(args.trials):
        values = metrics(invoke("--profile", args.directory, model, n, timed), "profile.")
        if values["steps"] != n or timed.read_bytes() != ref.read_bytes():
            raise ValueError(f"{model} profile changed the training trajectory")
        timed.unlink()
        row = [values[k + "_ns"] / n / 1000 for k in TIMERS]
        if min(row) < 0 or any(values[k + "_ns"] <= 0 for k in PHASES):
            raise ValueError("invalid phase times")
        samples.append(row)
    medians = [statistics.median(column) for column in zip(*samples)]
    print(f"{model} steps={n} trials={args.trials} checkpoint BITWISE PASS")
    print("stage         us/step    share")
    for name, value in zip(TIMERS, medians):
        print(f"{name:10} {value:10.2f} {100*value/sum(medians):7.2f}%")
    print(f"measured   {sum(medians):10.2f}", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("directory", type=Path, nargs="?", default=Path("models/mnist"))
    parser.add_argument("--steps", type=int, default=100)
    parser.add_argument("--trials", type=int, default=3)
    args = parser.parse_args()
    if not 1 <= args.steps <= 600 or args.trials < 1:
        parser.error("expected 1..600 steps and positive trials")
    subprocess.run([sys.executable, "tools/prepare-mnist.py", str(args.directory)], check=True)
    with tempfile.TemporaryDirectory() as root:
        for model in ("linear", "mlp"):
            benchmark(model, args, Path(root))
