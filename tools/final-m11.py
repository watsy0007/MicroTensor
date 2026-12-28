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


def latest(base, stage, recorded=None):
    paths = sorted(base.glob(f"{stage}-*/summary.json"), key=lambda p: p.stat().st_mtime_ns)
    if recorded:
        paths = [p for p in paths if read(p).get("source") == recorded]
    if not paths:
        raise ValueError(f"No {stage} report in {base} for {recorded or 'current selection'}")
    return paths[-1]


def compare(base, report, recorded=None):
    stages = ("core", "cpu", "metal")
    target = recorded or report["source"]
    report["compared_source"] = target
    print("Comparing reports for source", target, flush=True)
    inputs = [latest(base, stage, recorded) for stage in stages]
    report["inputs"] = [str(p) for p in inputs]
    core, cpu, metal = map(read, inputs)
    for stage, data, path in zip(stages, (core, cpu, metal), inputs):
        logits.require(data["stage"] == stage and data["status"] == "pass",
                       f"{path}: expected {stage} pass, got {data['stage']} {data['status']}")
        logits.require(data["source"] == target,
                       f"{path}: source {data['source']} differs from {target}. "
                       "Use compare --recorded-source SHA256 to check one archived build.")
    logits.require(core["exports"] == metal["exports"], "Metal export mismatch")
    for name, key, vocab in logits.MODELS:
        logits.require(cpu["models"][key] == metal["models"][key], f"different {key} files")
        for mode in MODES:
            tag = f"{name}-{mode}"
            print(tag, flush=True)
            logits.compare(inputs[1].parent / cpu["logits"][tag], inputs[2].parent / metal["logits"][tag], vocab)
            report.setdefault("checked", {})[tag] = len(logits.CHECKPOINTS)


def index_rates(data, stage):
    logits.require(data["stage"] == stage and data["status"] in ("pass", "transcribed"), f"invalid {stage} baseline")
    result = {}
    for row in data["rates"]:
        key = (row["model"], row["context"], row["mode"])
        logits.require(key not in result and all(math.isfinite(row[m]) and row[m] > 0 for m in METRICS),
                       f"duplicate or invalid rates: {key}")
        result[key] = row
    expected = {(n, c, m) for n, _, _ in logits.MODELS for c in C3["CONTEXTS"] for m in MODES}
    logits.require(result.keys() == expected, "expected exactly 20 C3 benchmark rows")
    return result


def verify_batch(root, stage, enabled):
    """Verify dispatch, independently of the environment requested by the runner."""
    backend = stage.split("-")[1]
    executed = 0
    for model, _, _ in logits.MODELS:
        for ctx in C3["CONTEXTS"]:
            expected = enabled and ctx >= 8 and (backend == "metal" or model == "smol")
            for mode in MODES:
                for repeat in range(2):
                    path = root / "rates" / f"{model}-{backend}-{ctx}-{mode}-{repeat}.bench.log"
                    lines = path.read_text().splitlines()
                    if backend == "cpu":
                        markers = [x for x in lines if x.startswith("cpu_ffn_batch=")]
                        wanted = ["cpu_ffn_batch=gemm"] if expected else []
                    else:
                        markers = [x for x in lines if x.startswith("metal_ffn_executed=")]
                        wanted = ["metal_ffn_executed=8"] * 3 if expected else []
                    logits.require(markers == wanted, f"{path}: expected {wanted}, got {markers}")
                    executed += int(expected)
    return executed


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
    p.add_argument("--c3-retest", action="store_true",
                   help="CPU Smol GEMM or Metal batch 8, compare with the rounded C3 table")
    p.add_argument("--recorded-source", metavar="SHA256",
                   help="compare only archived reports for this exact source fingerprint")
    p.add_argument("--dry-run", action="store_true")
    a = p.parse_args()
    stage = a.stage
    if a.recorded_source is not None:
        if stage != "compare" or len(a.recorded_source) != 64 or any(
                c not in "0123456789abcdef" for c in a.recorded_source):
            p.error("--recorded-source requires compare and a full lowercase SHA256")
    if a.c3_retest:
        if not stage.startswith("bench-"):
            p.error("--c3-retest only applies to benchmarks")
        if not a.baseline:
            a.baseline = Path("benches/baseline/c3-transcript") / stage / "summary.json"
        print("FFN batch: CPU Smol GEMM, Qwen dual unbatched" if stage == "bench-cpu"
              else "FFN batch: Metal 8", flush=True)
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
            env.update(MT_CPU_FFN_BATCH="gemm" if a.c3_retest and stage == "bench-cpu" else "off",
                       MT_METAL_FFN_BATCH="1" if a.c3_retest and stage == "bench-metal" else "0",
                       MT_VALIDATE_FFN="1")
            report["batch"] = {k: env[k] for k in ("MT_CPU_FFN_BATCH", "MT_METAL_FFN_BATCH")}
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
            compare(a.out, report, a.recorded_source)
        elif stage.startswith("bench-"):
            count = verify_batch(root, stage, a.c3_retest)
            report["batched_processes"] = count
            print(f"FFN dispatch verified: {count}/40 processes used batch")
            benchmark(root, report, a.baseline)
        logits.require(source_id() == report["source"], "sources changed during run")
        report["status"] = "pass"
    except BaseException as exc:
        report.update(status="fail", error=str(exc))
        raise
    finally:
        save()
    if a.recorded_source:
        print("M11 archived compare PASS", a.recorded_source, root / "summary.json")
    else:
        print("M11", stage, "PASS", root / "summary.json")


if __name__ == "__main__":
    main()
