"""Compare complete checkpoint bytes from separate MNIST processes."""
from pathlib import Path
import subprocess
import sys
import tempfile


def run(root, model, path, steps, source=None, invalid=False):
    cmd = ["build/train-mnist", str(root), model, "2", "--save", str(path),
           "--stop-step", str(steps)]
    if source:
        cmd.extend(["--resume", str(source)])
    proc = subprocess.run(cmd + ["+RTS", "-H8M", "-RTS"], text=True, capture_output=True)
    out = proc.stdout + proc.stderr
    if invalid:
        if not proc.returncode or "checkpoint I/O or validation failed" not in out:
            raise RuntimeError(out)
    elif proc.returncode or f"saved_step={steps}\npaused" not in out:
        raise RuntimeError(out)
    return out


def validate(root, tmp, model):
    direct, split, bad = (tmp / f"{model}-{x}.bin" for x in ("direct", "split", "bad"))
    run(root, model, direct, 613)
    run(root, model, split, 137)
    data = split.read_bytes()
    # All damaged inputs must leave the existing output file untouched.
    for payload in [data[:-1], data+b"!", data[:8]+bytes(8)+data[16:],
                    data[:-9]+bytes([data[-9] ^ 1])+data[-8:]]:
        bad.write_bytes(payload)
        run(root, model, split, 613, bad, invalid=True)
        if split.read_bytes() != data:
            raise RuntimeError("checkpoint overwritten on invalid restore")
    out = run(root, model, split, 613, split)
    if "restored_step=137" not in out or direct.read_bytes() != split.read_bytes():
        raise RuntimeError(f"{model} resume mismatch")
    print(f"{model} 137 -> 613 checkpoint BITWISE PASS ({direct.stat().st_size} bytes)", flush=True)


if __name__ == "__main__":
    directory = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("models/mnist")
    subprocess.run([sys.executable, "tools/prepare-mnist.py", str(directory)], check=True)
    with tempfile.TemporaryDirectory() as tmp:
        for model in ("linear", "mlp"):
            validate(directory, Path(tmp), model)
