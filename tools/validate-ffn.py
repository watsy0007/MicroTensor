"""Compare legacy, planned decode and compiled FFN prefill on the same device."""
import argparse
import math
import os
from pathlib import Path
import runpy
import subprocess
import tempfile

from logits import MODELS, read_row, require


def validate(root, binary, model, vocab, kernel, precision, mode, metal):
    out = root / (mode + ".bin")
    out.unlink(missing_ok=True)
    batch = mode == "batch"
    env = dict(os.environ, MT_VALIDATION_BIN=str(out), MT_VALIDATE_SELECTIVE="1",
               MT_VALIDATE_LAYER_BATCH="1", MT_VALIDATE_FFN="1", MT_LAYER_PLAN="unified",
               MT_FFN_PLAN="legacy" if mode == "legacy" else "planned",
               MT_ATTENTION_PLAN="planned", MT_GENERATED_OPS="all",
               MT_CPU_PREFILL="layer", MT_CPU_FFN_BATCH="compiled" if batch else "off",
               MT_METAL_PREFILL="chunk", MT_METAL_FFN_BATCH="1" if batch else "0")
    cmd = [str(binary), kernel] + ([] if metal else [precision]) + [str(model), str(vocab)]
    p = subprocess.run(cmd, env=env, capture_output=True, text=True)
    require(p.returncode == 0 and "SELECTIVE LOGITS: PASS" in p.stdout, p.stdout + p.stderr)
    marker = "metal_ffn_executed=8" if metal else "cpu_ffn_batch=compiled"
    require((marker in p.stderr.splitlines()) == batch, f"{mode}: unexpected batch path")
    require(out.stat().st_size == 47*vocab*4, f"{mode}: expected 47 logits rows")
    return out


def check(root, model, vocab, metal, dual):
    binary = Path("build/macos/validate-runtime" if metal else "build/validate-runtime")
    for kernel in ["native", "generated"]:
        for precision in (["float", "dual"] if dual and not metal else ["float"]):
            modes = ["legacy", "planned"] + ([] if precision == "dual" else ["batch"])
            files = [validate(root, binary, model, vocab, kernel, precision, m, metal) for m in modes]
            with files[0].open("rb") as a, files[1].open("rb") as b:
                for i in range(47):
                    require(read_row(a, vocab).tobytes() == read_row(b, vocab).tobytes(),
                            f"decoder mismatch at row {i}")
            worst = 0
            if len(files) == 3:
                with files[1].open("rb") as a, files[2].open("rb") as b:
                    for i in range(47):
                        x, y = read_row(a, vocab), read_row(b, vocab)
                        if i < 44:
                            require(x.tobytes() == y.tobytes(), f"AllLogits mismatch at row {i}")
                        else:
                            rel = math.dist(x, y) / max(math.hypot(*x), 1e-12)
                            require(rel <= 2e-5, f"LastLogits row {i}: relative L2 {rel}")
                            worst = max(worst, rel)
            result = f"batch max_rel_l2={worst:.4g}" if len(files) == 3 else "decode only"
            print(model.name, kernel, precision, "legacy/planned bitwise 47/47", result, "PASS")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--metal", action="store_true")
    parser.add_argument("--real", action="store_true", help="use QWEN and SMOL from the environment")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        if args.real:
            for _, var, _ in MODELS:
                require(bool(os.environ.get(var)), f"Set {var} to its GGUF path")
            for name, var, vocab in MODELS:
                check(root, Path(os.environ[var]), vocab, args.metal, name == "qwen")
        else:
            fixture = runpy.run_path(str(Path(__file__).with_name("smoke-gguf-plan.py")))["fixture"]
            for arch in ("llama", "qwen3"):
                model = root / (arch + ".gguf")
                fixture(model, arch, layers=2)
                check(root, model, 64, args.metal, arch == "qwen3")


if __name__ == "__main__":
    main()
