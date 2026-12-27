"""Report CPU times for revalidation and CSE on an already built graph."""
import ast
import statistics
import subprocess

print("case       steps nodes  kept validate_ms    cse_ms")
for n in (256, 1024, 4096):
    for mode in ("local", "distant", "duplicate"):
        trials = []
        for _ in range(3):
            line = subprocess.check_output(
                ["build/bench-tensor", mode, str(n)], text=True, timeout=120)
            nodes, kept, validate, cse = ast.literal_eval(line)
            trials.append((validate, cse))
        a, b = [statistics.median(xs) / 1e9 for xs in zip(*trials)]
        print(f"{mode:10} {n:5} {nodes:5} {kept:5} {a:11.3f} {b:9.3f}", flush=True)
