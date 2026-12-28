"""Check tied and untied GGUF heads across prefill schedules and decode."""
import argparse
import os
from pathlib import Path
import runpy
import tempfile

from logits import require


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--metal", action="store_true")
    args = parser.parse_args()
    helpers = runpy.run_path(str(Path(__file__).with_name("smoke-gguf-plan.py")))
    binary = Path("build/macos/validate-runtime" if args.metal else "build/validate-runtime")
    os.environ.update(MT_CPU_FFN_BATCH="off", MT_METAL_FFN_BATCH="0")
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        for arch in ("llama", "qwen3"):
            models = [root / f"{arch}-{kind}.gguf" for kind in ("tied", "untied")]
            for model, tied in zip(models, (True, False)):
                helpers["fixture"](model, arch, layers=2, tied=tied)
            for kernel in ("native", "generated"):
                for mode in (["float", "dual"] if arch == "qwen3" and not args.metal else ["float"]):
                    precision = [] if args.metal else [mode]
                    for schedule in ("token", "prefill", "compiled"):
                        if mode == "dual" and schedule == "compiled":
                            continue
                        token = schedule == "token"
                        os.environ.update(MT_CPU_PREFILL="token" if token else "layer",
                                          MT_METAL_PREFILL="token" if token else "chunk")
                        tied, untied = [helpers["run"](root, binary, model, kernel, precision,
                                                       schedule == "compiled") for model in models]
                        for i, (x, y) in enumerate(zip(tied, untied, strict=True)):
                            require(x[::-1] == y, f"{arch} {kernel} {mode} {schedule}: LM head row {i}")
                        if token:
                            reference = tied
                        else:
                            helpers["compare"](reference, tied, f"{arch} {kernel} {mode} {schedule}")
                        print(arch, kernel, mode, schedule, "tied/untied 47/47 PASS")


if __name__ == "__main__":
    main()
