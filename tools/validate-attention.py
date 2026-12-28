"""Verify KV prefix isolation and compare GGUF attention plans on one device."""
import argparse
import os
from pathlib import Path
import runpy
import subprocess
import tempfile

from logits import MODELS, read_row, require


def validate(root, binary, model, vocab, kernel, precision, mode, metal):
    out = root / (mode + ".bin")
    out.unlink(missing_ok=True)
    env = dict(os.environ, MT_VALIDATION_BIN=str(out), MT_VALIDATE_SELECTIVE="kv",
               MT_LAYER_PLAN="unified" if mode == "unified" else "split",
               MT_FFN_PLAN="planned", MT_ATTENTION_PLAN="legacy" if mode == "legacy" else "planned",
               MT_GENERATED_OPS="all", MT_CPU_PREFILL="layer", MT_CPU_FFN_BATCH="off",
               MT_METAL_PREFILL="chunk", MT_METAL_FFN_BATCH="0")
    cmd = [str(binary), kernel] + ([] if metal else [precision]) + [str(model), str(vocab)]
    p = subprocess.run(cmd, env=env, capture_output=True, text=True)
    require(p.returncode == 0 and "KV PREFIX: PASS" in p.stdout, p.stdout + p.stderr)
    require(out.stat().st_size == 24*vocab*4, f"{mode}: expected 24 logits rows")
    with out.open("rb") as f:
        rows = [read_row(f, vocab).tobytes() for _ in range(24)]
    # 17 full rows, two chunks and decode, reversed history, then three fresh tokens.
    for replay, ref in enumerate([7, 15, 16, None, 0, 1, 2], 17):
        if ref is not None:
            require(rows[replay] == rows[ref], f"{mode}: replay {replay} differs from {ref}")
    require(rows[20] != rows[16], f"{mode}: insensitive to changed token history")
    return rows


def check(root, model, vocab, metal, dual):
    binary = Path("build/macos/validate-runtime" if metal else "build/validate-runtime")
    for kernel in ["native", "generated"]:
        for precision in (["float", "dual"] if dual and not metal else ["float"]):
            def run(mode):
                return validate(root, binary, model, vocab, kernel, precision, mode, metal)
            reference = run("legacy")
            for mode in ("split", "unified"):
                for i, row in enumerate(run(mode)):
                    require(row == reference[i], f"{mode}: legacy mismatch at row {i}")
            print(model.name, kernel, precision, "legacy/split/unified bitwise 24/24 KV PASS")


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
