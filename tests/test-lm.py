"""Offline character batches, held-out loss and cross-process LM resume."""
import ctypes as c
import json
import math
import os
from pathlib import Path
import shlex
import subprocess
import tempfile


def batches(root):
    lib = root / "lm.so"
    flags = subprocess.check_output(["pkg-config", "--cflags", "--libs", "icu-uc"], text=True)
    subprocess.run([*shlex.split(os.getenv("CC", "cc")), "-std=c11", "-shared", "-fPIC",
                    "native/lm.c", *shlex.split(flags), "-o", str(lib)], check=True)
    api = c.CDLL(str(lib))
    i64, ptr, floats = c.c_int64, c.c_void_p, c.POINTER(c.c_float)
    api.mt_lm_open.argtypes = [c.c_char_p, c.c_char_p, i64, i64, c.POINTER(i64)]
    api.mt_lm_open.restype = ptr
    api.mt_lm_close.argtypes = [ptr]
    api.mt_lm_close.restype = None
    api.mt_lm_batch.argtypes = [ptr, i64, i64, floats, floats]
    api.mt_lm_batch.restype = i64
    api.mt_lm_char.argtypes = [ptr, i64]
    api.mt_lm_char.restype = i64
    path = root / "text"
    text = "夜里🌙下雨了。\n" * 92 + "晴" * 64
    path.write_text(text, encoding="utf-8")
    info = (i64 * 4)()
    data = api.mt_lm_open(bytes(path), bytes(root / "model"), 2, 16, info)
    assert data
    try:
        v, split, valid, _ = info
        assert (v, split, valid) == (9, 735, 2)
        alphabet = "".join(chr(api.mt_lm_char(data, i)) for i in range(v))
        assert alphabet == text[:8] + "晴"
        x, y = (c.c_float * 32)(), (c.c_float * (32 * v))()

        def sample(step):
            assert api.mt_lm_batch(data, step, 42, x, y)
            labels = []
            for i in range(32):
                row = y[i*v:(i+1)*v]
                assert sum(row) == 1 and row.count(1) == 1
                labels.append(alphabet[row.index(1)])
            return "".join(alphabet[int(t)] for t in x), "".join(labels)

        for i in range(valid):
            start = split + 32*i
            assert sample(-1-i) == (text[start:start+32], text[start+1:start+33])
        assert not api.mt_lm_batch(data, -valid-1, 42, x, y)
        for i in range(100):
            assert "晴" not in "".join(sample(i))
        a = sample(17)
        assert sample(21) != a and sample(17) == a
        for i in (0, 16):
            assert a[0][i:i+16] + a[1][i+15] in text[:split]
            assert a[0][i+1:i+16] == a[1][i:i+15]
    finally:
        api.mt_lm_close(data)
    print("UTF-8, shifted targets and deterministic windows PASS")


def run(path, target, output, *args, fail=False, arena="0", groups=0, profile=False, schedule="1"):
    env = dict(os.environ, MT_TRAIN_ARENA=arena, MT_TRAIN_GROUP=schedule if groups else "0")
    if groups:
        env.update(MT_TRAIN_MATMUL="1", MT_TRAIN_TRACE="1")
    flags = ["--profile"] if profile else []
    result = subprocess.run(["build/train-lm", *flags, str(path), str(target), "--save", str(output), *args],
                            text=True, capture_output=True, env=env)
    if fail:
        assert result.returncode > 0 and "saved_step=" not in result.stdout, result
        return
    assert result.returncode == 0 and f"saved_step={target}\n" in result.stdout, result
    if groups:
        trace, = [line for line in result.stdout.splitlines() if line.startswith("training.matmul_groups=")]
        lengths = json.loads(trace.split("=")[1])
        if schedule in ("mixed", "fused", "adaptive"):
            trace, = [line for line in result.stdout.splitlines() if line.startswith("training.group_ops=")]
            ops = json.loads(trace.split("=")[1])
            layers = (groups-1)//10
            fused = schedule != "mixed"
            adaptive = schedule == "adaptive"
            count = (7 if fused else 9)*layers + (0 if adaptive else 1)
            if adaptive and "scale" not in args:
                count = 0
            assert len(ops) == count
            assert list(map(len, ops)) == lengths
            assert all(g[0] == g[-1] == 0 and len(g) >= 2 for g in ops)
            expected = ([30*layers+2, 7*layers, layers, 2*layers, 2*layers, 5*layers]
                        if fused else [24*layers+2, 3*layers, layers, 0, 0, 3*layers])
            if adaptive:
                expected = [60, 14, 2, 4, 4, 10] if count else [0]*6
            assert [sum(g.count(k) for g in ops) for k in (0,1,2,3,4,7)] == expected
        else:
            assert lengths == [2]*groups, trace
    return [dict(item.split("=", 1) for item in line.split())
            for line in result.stdout.splitlines() if "val_loss=" in line]


def training(root):
    corpus = Path("examples/the-bell.txt")
    direct, split = root / "direct", root / "split"
    metrics = run(corpus, 120, direct)
    assert float(metrics[-1]["val_loss"]) < float(metrics[0]["val_loss"])
    for record in metrics:
        assert math.isclose(math.exp(float(record["val_loss"])), float(record["val_ppl"]))
    run(corpus, 37, split)
    before = split.read_bytes()
    other = root / "other"
    other.write_bytes(corpus.read_bytes()[:-2] + b".\n")
    run(other, 120, split, "--resume", split, fail=True)
    run(corpus, 120, split, "--resume", split, "--seed", "9", fail=True)
    run(corpus, 36, split, "--resume", split, fail=True)
    for payload in [b"ab"*100, b"x"*400, b"ab"*200 + b"\xff"]:
        other.write_bytes(payload)
        run(other, 1, split, fail=True)
    assert split.read_bytes() == before
    grouped = root / "grouped"
    timed = run(corpus, 120, grouped, "--resume", split, arena="1", groups=21, profile=True)
    for mode in ("mixed", "fused", "adaptive"):
        output = root / mode
        replay = run(corpus, 120, output, "--resume", split, arena="1", groups=21, profile=True, schedule=mode)
        assert replay == timed and output.read_bytes() == direct.read_bytes()
    resumed = run(corpus, 120, split, "--resume", split, arena="1")
    assert timed == resumed and grouped.read_bytes() == direct.read_bytes()
    assert [int(x["step"]) for x in resumed] == [37, 100, 120]
    assert resumed[1:] == metrics[1:] and direct.read_bytes() == split.read_bytes()
    print("Character LM loss, validation and 37 -> 120 checkpoint BITWISE PASS")


def presets(root):
    corpus = Path("examples/the-bell.txt")
    direct, split = root / "full", root / "partial"
    run(corpus, 3, direct)
    run(corpus, 3, split, "--preset", "tiny")
    assert direct.read_bytes() == split.read_bytes()
    for name in ("tiny", "wide", "deep", "long", "batch", "scale"):
        args = ("--preset", name)
        run(corpus, 3, direct, *args)
        run(corpus, 1, split, *args)
        before = split.read_bytes()
        run(corpus, 3, split, "--resume", split, "--preset", "wide" if name == "tiny" else "tiny", fail=True)
        assert split.read_bytes() == before
        groups = 41 if name == "deep" else 21
        for mode in ("mixed", "fused", "adaptive"):
            output = root / mode
            run(corpus, 3, output, *args, "--resume", split, arena="1", groups=groups, schedule=mode)
            assert direct.read_bytes() == output.read_bytes(), name
        run(corpus, 3, split, *args, "--resume", split, arena="1", groups=groups)
        assert direct.read_bytes() == split.read_bytes(), name
    run(corpus, 1, split, "--preset", "unknown", fail=True)
    run(corpus, 1, split, "--preset", "tiny", "--preset", "wide", fail=True)
    print("LM presets, incompatible resume and grouped restart BITWISE PASS")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as directory:
        batches(Path(directory))
        training(Path(directory))
        presets(Path(directory))
