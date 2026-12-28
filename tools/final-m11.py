"""M11 acceptance. Run core and cpu in Docker, metal and compare on the host."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import platform
import runpy
import subprocess
import sys
import tempfile
import time

import logits

C3 = runpy.run_path(str(Path(__file__).with_name("final-c3.py")))
ROOT = Path("benches/validation/m11")
MODES = ("native", "generated")
METRICS = ("prefill_tok_s", "decode_tok_s")
STAGES = ("core", "cpu", "metal", "compare", "bench-cpu", "bench-metal")


def commands(stage, root):
    if stage == "core":
        yield ["make", "-j4", "test-ad", "test-cpu-stack", "validate-m10", "validate-c31",
               "test-native-compile", "test-aot", "test-gemm", "test-weights", "test-linear",
               "test-ffn", "test-attention-kv", "test-transformer"]
        yield ["make", "-j4", "metal-export"]
    elif stage.startswith("bench-"):
        build, measure = C3["commands"](stage, root)
        yield ["make", "build/validate-runtime"] if stage == "bench-cpu" else build
        yield measure
    elif stage in ("cpu", "metal"):
        metal = ["--metal"] if stage == "metal" else []
        yield ["make", "-j4", "test-aot-metal", "metal-check", "metal"] if metal else ["make", "-j4", "cpu"]
        if metal:
            yield [sys.executable, "tools/validate-transformer.py", "--metal"]
        for check in ("attention", "ffn"):
            yield [sys.executable, f"tools/validate-{check}.py", *metal, "--real"]
        yield [sys.executable, "tools/validate-runtime.py", "--backend", stage, "--suite", "full",
               "--out", str(root), "--keep-outputs"]
        if not metal:
            # The normal CPU Qwen acceptance uses dual activations. For Metal
            # parity, rerun only Qwen with float activations on the same Q8_0 weights.
            for mode in MODES:
                yield ["build/validate-runtime", mode, "float", os.getenv("QWEN", "$QWEN"),
                       str(next(v for _, k, v in logits.MODELS if k == "QWEN"))]


def source_id():
    h = hashlib.sha256()
    for folder in ("src", "app", "native", "mk", "tools", "tests", "Makefile"):
        path = Path(folder)
        for f in sorted(path.rglob("*")) if path.is_dir() else [path]:
            if f.is_file() and not any(p.startswith(".") or p == "__pycache__" for p in f.parts):
                h.update(str(f).encode() + b"\0" + hashlib.sha256(f.read_bytes()).digest())
    return h.hexdigest()


def exports():
    files = ["build/macos/validate-runtime.c", "build/macos/generate-gguf.c",
             "build/macos/generated/kernel_table.h", "build/obj/tests/expr.metal",
             "build/obj/tests/expr.c", "build/obj/tests/expr-launches.h"]
    return {f: hashlib.sha256(Path(f).read_bytes()).hexdigest() for f in files}


def read(path):
    return json.loads(path.read_text())


def collect(root, stage, report):
    summary, = (root / stage).glob("full-*/summary.json")
    data = read(summary)
    logits.require(data["status"] == "pass" and data["backend"] == stage and data["suite"] == "full"
                   and data["parity"] == {"Layer": 16, "Attention": 16, "FFN": 16}, "incomplete full suite")
    report["models"] = {key: v["sha256"] for key, v in data["run"]["models"].items()}
    report["parity"] = data["parity"]
    report["logits"] = {}
    for name, _, vocab in logits.MODELS:
        for mode in MODES:
            path = summary.parent / "unified" / "logits" / f"{name}-{stage}-{mode}.bin"
            if stage == "cpu" and name == "qwen":
                path = root / f"qwen-float-{mode}.bin"
            logits.verify(path, vocab)
            report["logits"][f"{name}-{mode}"] = str(path.relative_to(root))


def latest(base, stage):
    paths = sorted(base.glob(f"{stage}-*/summary.json"), key=lambda p: p.stat().st_mtime_ns)
    if not paths:
        raise ValueError(f"No {stage} report in {base}")
    return paths[-1]


def compare(base, report):
    inputs = [latest(base, stage) for stage in ("core", "cpu", "metal")]
    report["inputs"] = [str(p) for p in inputs]
    core, cpu, metal = map(read, inputs)
    for stage, data in zip(("core", "cpu", "metal"), (core, cpu, metal)):
        logits.require(data["stage"] == stage and data["status"] == "pass"
                       and data["source"] == report["source"], f"stale or incomplete {stage}")
    logits.require(core["exports"] == metal["exports"], "Metal export mismatch")
    for name, key, vocab in logits.MODELS:
        logits.require(cpu["models"][key] == metal["models"][key], f"different {key} files")
        for mode in MODES:
            tag = f"{name}-{mode}"
            print(tag, flush=True)
            logits.compare(inputs[1].parent / cpu["logits"][tag], inputs[2].parent / metal["logits"][tag], vocab)
            report.setdefault("checked", {})[tag] = len(logits.CHECKPOINTS)


def index_rates(data, stage):
    logits.require(data["stage"] == stage and data["status"] == "pass", f"invalid {stage} baseline")
    result = {}
    for row in data["rates"]:
        key = (row["model"], row["context"], row["mode"])
        logits.require(key not in result and all(math.isfinite(row[m]) and row[m] > 0 for m in METRICS),
                       f"duplicate or invalid rates: {key}")
        result[key] = row
    expected = {(n, c, m) for n, _, _ in logits.MODELS for c in C3["CONTEXTS"] for m in MODES}
    logits.require(result.keys() == expected, "expected exactly 20 C3 benchmark rows")
    return result


def benchmark(root, report, baseline):
    stage = report["stage"]
    rows = C3["rates"](root / "rates", stage.split("-")[1])
    report["rates"] = rows
    old = index_rates(read(baseline), stage) if baseline else None
    report["baseline"] = str(baseline) if baseline else None
    report["comparison"] = "compared" if old else "not_compared"
    if not old:
        print("C3 NOT COMPARED: missing or ambiguous baseline. Specify --baseline.")
    print("model ctx mode prefill_tok_s decode_tok_s prefill_delta decode_delta")
    for r in rows:
        key = r["model"], r["context"], r["mode"]
        delta = []
        if old:
            for m in METRICS:
                change = 100 * (r[m] / old[key][m] - 1)
                r[m + "_delta_pct"] = change
                delta.append(f"{change:+.2f}%")
        print(*key, *(f"{r[m]:.3f}" for m in METRICS), *delta)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("stage", choices=STAGES)
    p.add_argument("--out", type=Path, default=ROOT)
    p.add_argument("--baseline", type=Path, help="C3 bench-<backend> summary.json")
    p.add_argument("--dry-run", action="store_true")
    a = p.parse_args()
    stage = a.stage
    if a.baseline and not stage.startswith("bench-"):
        p.error("--baseline only applies to benchmarks")
    if a.dry_run:
        if stage == "compare":
            print("Check latest core/cpu/metal reports and compare float logits")
        for cmd in commands(stage, a.out / "RUN"):
            print(*cmd)
        return
    if stage.startswith("bench-") and not a.baseline:
        candidates = list(Path("benches/validation/c3").glob(f"{stage}-*/summary.json"))
        if len(candidates) == 1:
            a.baseline = candidates[0]
    if a.baseline:
        index_rates(read(a.baseline), stage)
    if stage not in ("core", "compare"):
        for _, key, _ in logits.MODELS:
            if not Path(os.getenv(key, "")).is_file():
                p.error(f"{key} must point to a GGUF file")
    a.out.mkdir(parents=True, exist_ok=True)
    root = Path(tempfile.mkdtemp(prefix=stage + "-", dir=a.out))
    print("M11 results", root, flush=True)
    env = {k: v for k, v in os.environ.items() if not k.startswith("MT_") and
           k not in ("MAKEFLAGS", "MFLAGS", "GNUMAKEFLAGS", "TEST_ARGS")}
    report = dict(stage=stage, source=source_id(), platform=platform.platform(), jobs=[], status="running")

    def save():
        tmp = root / "summary.tmp"
        tmp.write_text(json.dumps(report, indent=2, allow_nan=False) + "\n")
        tmp.replace(root / "summary.json")

    save()
    try:
        if stage.startswith("bench-"):
            report["models"] = {}
            for _, key, _ in logits.MODELS:
                path = Path(env[key])
                h = hashlib.sha256()
                with path.open("rb") as f:
                    for block in iter(lambda: f.read(1024 * 1024), b""):
                        h.update(block)
                report["models"][key] = h.hexdigest()
        if stage == "metal":
            report["exports"] = exports()
            core = read(latest(a.out, "core"))
            logits.require(core["status"] == "pass" and core["source"] == report["source"]
                           and core["exports"] == report["exports"], "rerun core in Docker before Metal")
        for i, cmd in enumerate(commands(stage, root), 1):
            log = root / f"{i:02}.log"
            job = dict(command=cmd, log=log.name)
            report["jobs"].append(job)
            print("+", *cmd, flush=True)
            extra = {}
            if cmd[0] == "build/validate-runtime":
                extra["MT_VALIDATION_BIN"] = str((root / f"qwen-float-{cmd[1]}.bin").resolve())
            start = time.monotonic()
            with log.open("w") as f:
                result = subprocess.run(cmd, env={**env, **extra}, stdout=f, stderr=subprocess.STDOUT)
            job.update(seconds=round(time.monotonic()-start, 3), exit_code=result.returncode)
            text = log.read_text(errors="replace")
            print("\n".join(text.splitlines()[-4:]), flush=True)
            result.check_returncode()
            if extra:
                logits.require("M552 RUNTIME: PASS" in text, "missing float lifecycle PASS")
            save()
        if stage == "core":
            report["exports"] = exports()
        elif stage in ("cpu", "metal"):
            collect(root, stage, report)
        elif stage == "compare":
            compare(a.out, report)
        elif stage.startswith("bench-"):
            benchmark(root, report, a.baseline)
        logits.require(source_id() == report["source"], "sources changed during run")
        report["status"] = "pass"
    except BaseException as exc:
        report.update(status="fail", error=str(exc))
        raise
    finally:
        save()
    print("M11", stage, "PASS", root / "summary.json")


if __name__ == "__main__":
    main()
