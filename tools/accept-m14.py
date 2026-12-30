"""Serial M14 training, export and shared CPU/Metal inference acceptance."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import statistics
import struct
import subprocess
import tempfile

ROOT = Path("build/m14")
MODEL = ROOT / "the-bell.gguf"
CORPUS = Path("examples/the-bell.txt")
PROMPT = "The bell"
PHASES = ("gather", "bind", "forward", "backward", "optimizer", "output", "check", "other")
VOCAB = 38


def check(condition, message):
    if not condition:
        raise RuntimeError(message)


def run(*args, **settings):
    env = {k: v for k, v in os.environ.items() if not k.startswith("MT_")}
    return subprocess.check_output(args, text=True, env={**env, **settings})


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def train(path, steps, profile=False, resume=None):
    flags = ["--profile"] if profile else []
    extra = ["--resume", resume] if resume else []
    log = run("build/train-lm", *flags, CORPUS, str(steps), "--save", path, *extra,
              MT_TRAIN_ARENA="1" if resume else "0")
    check(log.endswith(f"saved_step={steps}\n"), "missing final checkpoint")
    return [dict(field.split("=", 1) for field in line.split()) for line in log.splitlines()]


def training(tmp):
    baseline, timed = tmp / "normal", tmp / "profile"
    trials = []
    measured = 500 - 50
    for i in range(3):
        plain = train(baseline, 500)
        prof = train(timed, 500, profile=True)
        check(baseline.read_bytes() == timed.read_bytes(), "profiling changed checkpoint")
        if i == 0:
            fingerprint = digest(baseline)
        check(digest(baseline) == fingerprint, "training not reproducible")
        plan = {k[5:]: int(v) for row in prof for k, v in row.items() if k.startswith("plan.")}
        check(plan["parameters"] == 19808 and plan["slots"] == 39618, "model dimensions")
        check(plan["peak_live_bytes"] <= plan["arena_bytes"] <= plan["materialized_bytes"],
              "inconsistent memory plan")
        samples = [r for r in prof if "profile_steps" in r]
        check(sum(int(r["profile_steps"]) for r in samples) == measured, "missing profile blocks")
        phases = {key: sum(int(r[key + "_ns"]) for r in samples) / measured / 1000 for key in PHASES}
        check(min(phases.values()) >= 0 and min(phases[k] for k in PHASES[2:5]) > 0, "phase clock")
        elapsed = sum(int(r["train_ns"]) for r in plain if "train_ns" in r and int(r["step"]) > 50)
        compile_ns = next(int(r["profile.compile_ns"]) for r in prof if "profile.compile_ns" in r)
        check(elapsed > 0 and compile_ns > 0, "invalid training clock")
        trials.append(dict(compile_ms=compile_ns / 1e6, step_us=elapsed / measured / 1000,
                           tokens_s=32 * measured * 1e9 / elapsed, **phases))
    med = {key: statistics.median(t[key] for t in trials) for key in trials[0]}
    print(f"500 steps x 3 pairs BITWISE PASS, compile={med['compile_ms']:.2f} ms, "
          f"step={med['step_us']:.2f} us, tokens/s={med['tokens_s']:.0f}")
    print("Profile us/step:", " ".join(f"{k}={med[k]:.2f}" for k in PHASES))

    final, resumed = tmp / "full", tmp / "resumed"
    rows = train(final, 3000)
    restart = train(resumed, 3000, resume=baseline)
    check(any(r.get("restored_step") == "500" for r in restart), "missing restore")
    check(final.read_bytes() == resumed.read_bytes(), "500 -> 3000 checkpoint mismatch")
    validation = [r for r in rows if "val_loss" in r]
    first, last = (float(r["val_ppl"]) for r in (validation[0], validation[-1]))
    check([int(r["step"]) for r in validation] == list(range(0, 3001, 100)), "missing validation")
    check(1 <= last < first and math.isfinite(first), "held-out perplexity did not improve")
    print(f"500 -> 3000 BITWISE PASS, held-out perplexity {first:.4f} -> {last:.4f}")
    export = run("build/export-lm", final, MODEL)
    check("positions=16 logits=608 " in export, "missing training/decoder comparison")
    print(export.strip())
    return dict(trials=trials, median=med, plan=plan, validation=validation,
                checkpoint_sha256=digest(final), export=export)


def inference(tmp, metal):
    root = Path("build/macos" if metal else "build")
    command = [root / "validate-runtime", "native", *([] if metal else ["float"]), MODEL]
    dump = tmp / "logits.bin"
    log = run(*command, str(VOCAB), MT_VALIDATE_SELECTIVE="lm", MT_VALIDATION_BIN=str(dump))
    check("LM LOGITS: PASS" in log, "missing cached logits")
    logits = struct.unpack("<608f", dump.read_bytes())
    check(all(map(math.isfinite, logits)), "nonfinite logits")
    mode = ["--backend", "metal"] if metal else ["--mode", "float"]
    text = run(root / "generate-gguf", MODEL, "--prompt", PROMPT, "--steps", "33", *mode)
    check(len(text) == 33 and set(text) <= set(CORPUS.read_text(encoding="utf-8")), "invalid continuation")
    bench = run(*command, "8", "8", "11", MT_PREFILL_LOGITS="last")
    check("M455 PERSISTENT BENCHMARK: PASS" in bench, "incomplete inference trials")
    rates = {}
    for k in ("prefill_tok_s", "decode_tok_s"):
        values = [float(s.split("=")[1]) for s in bench.splitlines() if s.startswith(k + "=")]
        check(len(values) == 11 and all(math.isfinite(v) and v > 0 for v in values), k)
        rates[k] = statistics.median(values[1:])
    print(f"Prefill {rates['prefill_tok_s']:.0f} tok/s, decode {rates['decode_tok_s']:.0f} tok/s")
    print(PROMPT + text)
    return dict(logits=logits, continuation=text, **rates)


def compare(cpu, metal):
    x, y = cpu["logits"], metal["logits"]
    check(len(x) == len(y) == 608 and all(map(math.isfinite, x)), "invalid CPU reference")
    err = max(abs(a-b) for a, b in zip(x, y))

    def winners(values):
        return [max(range(VOCAB), key=lambda j: values[i+j]) for i in range(0, 608, VOCAB)]

    print(f"CPU/Metal max_abs={err:.7g}")
    check(err < 1e-4 and winners(x) == winners(y), "CPU/Metal logits mismatch")
    check(cpu["continuation"] == metal["continuation"], "CPU/Metal generation mismatch")


def main(metal):
    ROOT.mkdir(parents=True, exist_ok=True)
    baseline = ROOT / "cpu.json"
    with tempfile.TemporaryDirectory() as directory:
        tmp = Path(directory)
        if metal:
            cpu = json.loads(baseline.read_text())
            check(cpu["gguf_sha256"] == digest(MODEL), "GGUF differs from CPU run")
            report = inference(tmp, True)
            compare(cpu, report)
        else:
            report = training(tmp)
            report.update(inference(tmp, False))
        report["gguf_sha256"] = digest(MODEL)
        dest = ROOT / "metal.json" if metal else baseline
        dest.write_text(json.dumps(report, indent=2, allow_nan=False) + "\n")
        print(f"M14 {dest.stem} PASS {dest}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--metal", action="store_true", help="compare with Docker output on macOS")
    main(parser.parse_args().metal)
