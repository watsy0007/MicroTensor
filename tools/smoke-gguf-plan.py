"""Exercise real GGUF prefill/decode with tiny synthetic weights, without downloads."""
import argparse
import math
import os
from pathlib import Path
import struct
import subprocess
import tempfile


def string(s):
    data = s.encode()
    return struct.pack("<Q", len(data)) + data


def fixture(path, arch, layers=1, *, tied=True, wide_heads=False):
    # Two query heads, one KV head and a non-square FFN.
    d, h, f = (64, 128, 192) if wide_heads else (128, 64, 192)
    q = 2*h
    meta = [string("general.architecture") + struct.pack("<I", 8) + string(arch)]
    for key, value in [("embedding_length", d), ("feed_forward_length", f),
                       ("block_count", layers), ("attention.head_count", 2),
                       ("attention.head_count_kv", 1), ("context_length", 128)]:
        meta.append(string(arch + "." + key) + struct.pack("<II", 4, value))
    if wide_heads:
        meta.append(string(arch + ".attention.key_length") + struct.pack("<II", 4, h))
    meta.append(string(arch + ".attention.layer_norm_rms_epsilon") + struct.pack("<If", 6, 1e-5))
    meta.append(string("tokenizer.ggml.tokens") + struct.pack("<IIQ", 9, 8, 64)
                + b"".join(string(str(i)) for i in range(64)))
    tensors = [("token_embd", (d, 64)), ("output_norm", (d,)),
               ("blk.0.attn_norm", (d,)), ("blk.0.attn_q", (d, q)),
               ("blk.0.attn_k", (d, h)), ("blk.0.attn_v", (d, h)),
               ("blk.0.attn_output", (q, d)), ("blk.0.ffn_norm", (d,)),
               ("blk.0.ffn_gate", (d, f)), ("blk.0.ffn_up", (d, f)),
               ("blk.0.ffn_down", (f, d))]
    if arch == "qwen3":
        tensors.extend([("blk.0.attn_q_norm", (h,)), ("blk.0.attn_k_norm", (h,))])
    block = [(name, dims) for name, dims in tensors if name.startswith("blk.0.")]
    for i in range(1, layers):
        tensors.extend((name.replace("blk.0.", f"blk.{i}."), dims) for name, dims in block)
    if not tied:
        tensors.append(("output", (d, 64)))
    desc, data = bytearray(), bytearray()
    for seed, (name, dims) in enumerate(tensors):
        quant = arch == "qwen3" and len(dims) == 2
        data.extend(bytes(-len(data) % 32))
        desc.extend(string(name + ".weight") + struct.pack("<I", len(dims)))
        desc.extend(struct.pack("<" + "Q" * len(dims) + "IQ", *dims, 8 if quant else 0, len(data)))
        n = math.prod(dims)
        values = [((i * 17 + i // 13 + seed * 7) % 61) - 30 for i in range(n)]
        if name == "token_embd":
            embedding = values
        if name == "output":
            # A distinct LM head with a known exact permutation of the logits.
            values = [x for start in reversed(range(0, n, d)) for x in embedding[start:start+d]]
        if quant:
            for i in range(0, n, 32):
                data.extend(struct.pack("<e32b", 1/512, *values[i:i+32]))
        elif len(dims) == 1:
            data.extend(struct.pack("<f", 1.0) * n)
        else:
            data.extend(struct.pack(f"<{n}f", *(v/512 for v in values)))
    header = struct.pack("<4sIQQ", b"GGUF", 3, len(tensors), len(meta)) + b"".join(meta) + desc
    path.write_bytes(header + bytes(-len(header) % 32) + data)


def run(root, binary, model, mode, precision, compiled=False):
    out = root / (model.stem + "-" + mode + ".bin")
    out.unlink(missing_ok=True)
    env = dict(os.environ, MT_VALIDATION_BIN=str(out), MT_VALIDATE_SELECTIVE="1",
               MT_VALIDATE_LAYER_BATCH="1", MT_LAYER_PLAN="unified",
               MT_GENERATED_OPS="all", MT_FFN_PLAN="planned", MT_ATTENTION_PLAN="planned")
    marker = None
    if compiled:
        if precision:
            env.update(MT_CPU_PREFILL="layer", MT_CPU_FFN_BATCH="compiled")
            marker = "cpu_ffn_batch=compiled"
        else:
            env.update(MT_METAL_PREFILL="chunk", MT_METAL_FFN_BATCH="1")
            marker = "metal_ffn_batch=8"
    proc = subprocess.run([str(binary.resolve()), mode, *precision, str(model), "64"],
                          env=env, text=True, stderr=subprocess.PIPE)
    if proc.returncode or (marker and marker not in proc.stderr.splitlines()):
        raise RuntimeError(f"{mode} failed or missing {marker}\n{proc.stderr}")
    # AllLogits emits 35 + 8 + 1 rows. LastLogits emits the two tails and decode.
    rows = list(struct.iter_unpack("=64f", out.read_bytes()))
    if len(rows) != 47 or any(len(set(row)) < 2 for row in rows):
        raise ValueError(f"{mode}: missing or degenerate logits")
    compare([rows[34], rows[42], rows[43]], rows[44:], mode + " selective")
    return rows


def compare(xs, ys, label):
    for x, y in zip(xs, ys, strict=True):
        error = math.dist(x, y) / max(math.hypot(*x), 1e-12)
        if not error <= 2e-5:
            raise ValueError(f"{label}: relative L2 {error}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--metal", action="store_true")
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--compiled", action="store_true", help="exercise compiled FFN projections")
    group.add_argument("--weights-only", action="store_true", help="check mapped FFN planning only")
    parser.add_argument("--baseline", type=Path, help="C3 validate-runtime on the same backend")
    args = parser.parse_args()
    binary = Path("build/macos/validate-runtime" if args.metal else "build/validate-runtime")
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        for arch, mode in [("llama", "float"), ("qwen3", "dual")]:
            model = root / (arch + ".gguf")
            fixture(model, arch)
            if args.weights_only:
                subprocess.run(["build/obj/tests/weights", str(model)], check=True)
                continue
            if args.compiled and not args.metal:
                subprocess.run(["build/obj/tests/linear", str(model)], check=True)
                mode = "float"  # Q8_0 storage, FP32 activations
            precision = [] if args.metal else [mode]
            native, generated = [run(root, binary, model, k, precision, args.compiled) for k in ("native", "generated")]
            compare(native, generated, arch)
            if args.baseline:
                for k, rows in [("native", native), ("generated", generated)]:
                    compare(run(root, args.baseline, model, k, precision), rows, arch + " C3 " + k)
            print(arch, "synthetic GGUF native/generated 47 rows PASS")


if __name__ == "__main__":
    main()
