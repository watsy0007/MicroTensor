"""Measure process startup, expression lowering and validation, without execution."""
import ast
import statistics
import subprocess
import time

print("case size nodes median_ms")
for mode, n, count in [
    ("tree", 12, 13), ("shared-tree", 12, 13),
    ("tree", 16, 17), ("shared-tree", 16, 17),
    ("tree", 32, 33), ("shared-tree", 32, 33),
    ("array", 32768, 2),
    ("gradient", 6, 13), ("shared-gradient", 6, 13),
]:
    samples = []
    for _ in range(6):
        start = time.perf_counter()
        result = subprocess.check_output(
            ["build/bench-expr", mode, str(n)], text=True, timeout=30)
        samples.append(1000 * (time.perf_counter() - start))
        if ast.literal_eval(result) != (count - 1, count):
            raise RuntimeError(f"{mode}: unexpected (output id, node count) {result}")
    print(mode, n, count, f"{statistics.median(samples[1:]):.3f}", flush=True)
