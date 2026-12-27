"""Compare final FFN fan-out on the reference CPU. Timing is diagnostic only."""
import argparse
import ast
from pathlib import Path
import runpy
from statistics import median
import subprocess

import numpy as np

m10 = runpy.run_path(str(Path(__file__).with_name("validate-m10.py")))


def reference(task, n):
    def oracle(x):
        if task == "grad":
            return m10["gradient"](x, n)
        y = m10["forward"](x, n)
        return np.mean(y*y) if task == "loss" else y
    return np.stack([np.ravel(oracle(x)) for x in m10["SAMPLES"]])


def measure(mode, task, n, expected, repeats):
    cmd = ["build/validate-c31", mode, task, str(n)]
    builds, eager, runs = [], [], []
    peak = 0.0
    outputs = []
    for _ in range(repeats):
        lines = subprocess.check_output(cmd, text=True, timeout=120).splitlines()
        if len(lines) != 7:
            raise RuntimeError(f"unexpected output for {cmd}: {lines}")
        nodes, products, build = ast.literal_eval(lines[0])
        # Both forms must lower to the explicit-sharing baseline.
        target = {"forward": (32*n + 1, 3*n),
                  "loss": (32*n + 7, 3*n),
                  "grad": (70*n + 16, 6*n)}[task]
        if (nodes, products) != target:
            raise RuntimeError(f"{cmd}: got {(nodes, products)}, expected {target}")
        builds.append(build)
        for i, line in enumerate(lines[1:]):
            (direct, a), (reuse, b) = ast.literal_eval(line)
            np.testing.assert_array_equal(a, b)
            outputs.append(a)
            ref = expected[i % len(expected)]
            if np.shape(a) != ref.shape or not np.isfinite(a).all():
                raise ValueError(f"{cmd}: invalid result {a}")
            np.testing.assert_allclose(a, ref, atol=2e-5, rtol=2e-4)
            peak = max(peak, np.max(np.abs(ref - a)))
            if i:  # first execution warms the program
                eager.append(direct)
                runs.append(reuse)
    times = " ".join(f"{median(t)/1e9:9.3f}" for t in (builds, eager, runs))
    print(f"{mode:5} {task:7} {n:2} {nodes:5} {products:4} {times} {peak:.3g}", flush=True)
    return np.asarray(outputs, dtype=np.float32)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--large", action="store_true")
    args = parser.parse_args()
    print("mode  pass     n nodes   mm  build_ms   eval_ms    run_ms max_abs")
    count = 0
    for n in ((16, 32) if args.large else (1, 2, 4, 8)):
        for task in ("forward", "loss", "grad"):
            expected = reference(task, n)
            repeats = 3 if args.large else 1
            shared = measure("share", task, n, expected, repeats)
            count += 1
            if task != "forward":
                plain = measure("plain", task, n, expected, repeats)
                np.testing.assert_array_equal(plain.view(np.uint32), shared.view(np.uint32),
                                              err_msg=f"{task} depth {n}")
                count += 1
    print(f"C3.2 sharing: {count} cases PASS")


if __name__ == "__main__":
    main()
