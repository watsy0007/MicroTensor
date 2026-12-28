"""Run the two fixed CPU baselines sequentially and enforce held-out accuracy."""
import argparse
import re
import subprocess
import sys
from pathlib import Path


def validate(directory, model, epochs, required):
    cmd = ["build/train-mnist", str(directory), model, str(epochs), "+RTS", "-H8M", "-RTS"]
    with subprocess.Popen(cmd, stdout=subprocess.PIPE, text=True) as proc:
        lines = []
        for line in proc.stdout:
            print(line, end="", flush=True)
            lines.append(line.strip())
        if proc.wait():
            raise SystemExit(f"{model} exited with status {proc.returncode}")
    times = [float(line.split("seconds=")[1].split()[0])
             for line in lines if line.startswith("epoch=")]
    result = re.match(r"correct=(\d+)/10000 ", lines[-1]) if lines else None
    if len(times) != epochs or not result or not required <= int(result[1]) <= 10000:
        raise SystemExit(f"{model} failed, expected {epochs} epochs and >= {required}/10000")
    print(f"{model} PASS train_s={sum(times):.3f} images_s={60000*epochs/sum(times):.1f}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("directory", nargs="?", type=Path, default=Path("models/mnist"))
    root = parser.parse_args().directory
    subprocess.run([sys.executable, "tools/prepare-mnist.py", str(root)], check=True)
    validate(root, "linear", 3, 9000)
    validate(root, "mlp", 5, 9700)
