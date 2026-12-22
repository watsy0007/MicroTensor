"""Measure process startup + graph building and validation. No model or CSE."""
import statistics
import subprocess
import time

print('nodes outputs median_ms')
for n in (64, 256, 1024, 4096):
    for stride in (n+1, 16):
        samples = []
        for trial in range(4):
            start = time.perf_counter()
            checksum = subprocess.check_output(
                ['build/bench-graph', str(n), str(stride)], text=True)
            elapsed = 1000 * (time.perf_counter() - start)
            if int(checksum) != n + sum(range(n-stride, -1, -stride)):
                raise RuntimeError('unexpected graph outputs')
            if trial:
                samples.append(elapsed)
        print(n+1, 1+n//stride, f'{statistics.median(samples):.3f}', flush=True)
