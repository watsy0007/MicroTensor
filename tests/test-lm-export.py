"""Offline FP32 checkpoint to GGUF and cached character generation."""
from pathlib import Path
import json
import struct
import subprocess
import tempfile


def run(*args, fail=False):
    result = subprocess.run(args, text=True, capture_output=True)
    if fail:
        assert result.returncode > 0, result
    else:
        assert result.returncode == 0, result
    return result.stdout


def bpe(root):
    # A minimal tokenizer-only GGUF keeps the existing GPT-2 path covered.
    def string(s):
        return struct.pack("<Q", len(s)) + s.encode("ascii")

    def entry(name, kind, payload):
        return string("tokenizer.ggml." + name) + struct.pack("<I", kind) + payload

    data = struct.pack("<4sIQQ", b"GGUF", 3, 0, 5)
    data += entry("model", 8, string("gpt2")) + entry("pre", 8, string("smollm"))
    data += entry("tokens", 9, struct.pack("<IQ", 8, 3) + string("a") + string("b") + string("ab"))
    data += entry("merges", 9, struct.pack("<IQ", 8, 1) + string("a b"))
    data += entry("token_type", 9, struct.pack("<IQiii", 5, 3, 1, 1, 1))
    model = root / "bpe.gguf"
    model.write_bytes(data + bytes(-len(data) % 32))
    assert json.loads(run("build/generate-gguf", model, "--encode", "aba")) == [2, 0]


def check(root):
    text = root / "story.txt"
    checkpoint = root / "tiny.ckpt"
    gguf = root / "tiny.gguf"
    alphabet = "夜里🌙下雨了。\n"
    text.write_text(alphabet * 100, encoding="utf-8")
    run("build/train-lm", text, "15", "--seed", "17", "--save", checkpoint)
    text.unlink()
    log = run("build/export-lm", checkpoint, gguf)
    assert "positions=16 logits=128 " in log, log
    data = gguf.read_bytes()
    saved = checkpoint.read_bytes()
    assert struct.unpack_from("<4sIQ", data) == (b"GGUF", 3, 20)
    # All char-lm-v1 rows are multiples of 32 bytes. No optimizer payload,
    # no transposition and no duplicate copy of the tied output projection.
    start = 24 + struct.unpack_from("<Q", saved, 16)[0]
    size = 4 * (len(alphabet)*32 + 32 + 2*(2*32 + 3*32*32 + 3*32*64))
    assert data[-size:] == saved[start:start+size]
    assert struct.pack("<Q", len("output.weight")) + b"output.weight" not in data[:-size]

    def generate(prompt, steps):
        return run("build/generate-gguf", gguf, "--prompt", prompt, "--steps", str(steps), "--mode", "float")

    assert json.loads(run("build/generate-gguf", gguf, "--encode", alphabet)) == list(range(8))
    run("build/generate-gguf", gguf, "--encode", "?", fail=True)
    prompt = alphabet * 2
    suffix = generate(prompt, 4)
    assert len(suffix) == 4 and set(suffix) <= set(alphabet), repr(suffix)
    for i, ch in enumerate(suffix):
        assert generate((prompt + suffix[:i])[-16:], 1) == ch
    tokens = run("build/generate-gguf", gguf, "--tokens", "0,1,2", "--steps", "8", "--mode", "float")
    ids = [int(s[6:]) for s in tokens.splitlines() if s.startswith("token=")]
    assert len(ids) == 8 and "".join(alphabet[i] for i in ids) == generate(alphabet[:3], 8)

    run("build/export-lm", checkpoint, checkpoint, fail=True)
    assert checkpoint.read_bytes() == saved
    for bad in [saved[:22], saved[:-1], saved[:-10] + bytes([saved[-10] ^ 1]) + saved[-9:]]:
        checkpoint.write_bytes(bad)
        run("build/export-lm", checkpoint, gguf, fail=True)
        assert gguf.read_bytes() == data
    print("FP32 payload, Unicode tokens, rolling generation and invalid export PASS")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as directory:
        bpe(Path(directory))
        check(Path(directory))
        for preset in ("long", "scale"):
            source = Path(directory) / f"{preset}.ckpt"
            run("build/train-lm", "examples/the-bell.txt", "2", "--preset", preset, "--save", source)
            log = run("build/export-lm", source, Path(directory) / f"{preset}.gguf")
            assert "positions=64 logits=2432 " in log, log
            print(f"{preset} checkpoint export PASS")
