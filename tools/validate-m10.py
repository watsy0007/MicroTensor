"""Independent NumPy FP64 oracle for the MicroTensor M10 CPU acceptance suite."""
import ast
import statistics
import subprocess

import numpy as np

SAMPLES = np.array([[[0.4, -0.7], [0.5, 0.2]], [[-0.6, 0.25], [0.1, -0.8]]])
GATE = np.array([[0.5, -0.25], [0.2, 0.1], [-0.3, 0.4]])
UP = np.array([[0.1, 0.3], [-0.4, 0.2], [0.5, 0.6]])
DOWN = np.array([[0.3, 0.2, -0.1], [0.2, -0.5, 0.4]])


def forward(x, depth):
    for _ in range(depth):
        h = x / np.sqrt(np.mean(x*x, axis=-1, keepdims=True) + 1e-6)
        h *= [1, 0.75]
        gate = h @ GATE.T
        x = x + (gate / (1 + np.exp(-gate)) * (h @ UP.T)) @ DOWN.T
    return x


def gradient(x, depth):
    result = np.empty_like(x)
    for index in np.ndindex(x.shape):
        step = np.zeros_like(x)
        step[index] = 1e-5
        hi = np.mean(forward(x + step, depth)**2)
        lo = np.mean(forward(x - step, depth)**2)
        result[index] = (hi - lo) / (2 * step[index])
    return result


def check(mode, direction, depth):
    cmd = ["build/validate-m10", mode, direction, str(depth)]
    lines = subprocess.check_output(cmd, text=True, timeout=90).splitlines()
    if len(lines) != 7:
        raise RuntimeError(f"unexpected output for {cmd}: {lines}")
    nodes, build = ast.literal_eval(lines[0])
    oracle = forward if direction == "forward" else gradient
    expected = [oracle(x, depth).ravel() for x in SAMPLES]
    times = []
    peak = 0.0
    for i, line in enumerate(lines[1:]):
        (direct, a), (reused, b) = ast.literal_eval(line)
        np.testing.assert_array_equal(a, b)
        ref = expected[i % 2]
        np.testing.assert_allclose(a, ref, atol=2e-5, rtol=2e-4, equal_nan=False)
        peak = max(peak, np.max(np.abs(ref - a)))
        if i:
            times.append((direct, reused))
    eager, run = [statistics.median(col) / 1e9 for col in zip(*times)]
    print(f"{mode:6} {direction:7} {depth:2} {nodes:5} {build/1e9:9.3f} "
          f"{eager:9.3f} {run:9.3f} {peak:.3g}", flush=True)
    return nodes


if __name__ == "__main__":
    print("mode   pass     n nodes  build_ms   eval_ms    run_ms max_abs")
    for direction in ("forward", "grad"):
        for depth in (1, 2, 4):
            check("raw", direction, depth)
        sizes = [check("shared", direction, n) for n in (1, 2, 4, 8)]
        if any(b > 2*a for a, b in zip(sizes, sizes[1:])):
            raise RuntimeError(f"unexpected shared graph growth: {sizes}")
    print("M10 FFN: 14/14 PASS")
