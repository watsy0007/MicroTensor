import os
import json
from pathlib import Path
import struct
from collections import Counter

FIXED = {
    0: 1,   # UINT8
    1: 1,   # INT8
    2: 2,   # UINT16
    3: 2,   # INT16
    4: 4,   # UINT32
    5: 4,   # INT32
    6: 4,   # FLOAT32
    7: 1,   # BOOL
    10: 8,  # UINT64
    11: 8,  # INT64
    12: 8,  # FLOAT64
}

TYPES = {
    0: "F32",
    1: "F16",
    8: "Q8_0",
    30: "BF16",
}

def inspect(path):
    with open(path, "rb") as f:
        def read(n):
            b = f.read(n)
            if len(b) != n:
                raise EOFError("truncated GGUF")
            return b

        def u32():
            return struct.unpack("<I", read(4))[0]

        def u64():
            return struct.unpack("<Q", read(8))[0]

        def string():
            return read(u64()).decode("utf-8")

        def skip_value(t):
            if t in FIXED:
                f.seek(FIXED[t], 1)
            elif t == 8:
                f.seek(u64(), 1)
            elif t == 9:
                item_type = u32()
                count = u64()

                if item_type in FIXED:
                    f.seek(FIXED[item_type] * count, 1)
                else:
                    for _ in range(count):
                        skip_value(item_type)
            else:
                raise ValueError(f"unknown metadata type {t}")

        assert read(4) == b"GGUF"

        version = u32()
        assert version in (2, 3), version

        tensors = u64()
        metadata = u64()

        for _ in range(metadata):
            string()
            skip_value(u32())

        print(f"descriptor_tensors={tensors} metadata={metadata}")
        counts = Counter()
        elements = Counter()

        for _ in range(tensors):
            name = string()
            ndim = u32()
            dims = [u64() for _ in range(ndim)]
            dtype = u32()
            offset = u64()

            if not name.endswith("_norm.weight"):
                continue

            size = 1
            for d in dims:
                size *= d

            kind = TYPES.get(dtype, str(dtype))

            counts[kind] += 1
            elements[kind] += size

            print(
                f"{name:32s} "
                f"type={kind:6s} "
                f"dims={dims} "
                f"offset={offset}"
            )

        print("\n=== NORM STORAGE SUMMARY ===")

        for kind, count in sorted(counts.items()):
            print(
                f"type={kind} "
                f"tensors={count} "
                f"elements={elements[kind]} "
                f"fp32_bytes={elements[kind]*4}"
            )

        print(f"total_tensors={sum(counts.values())}")
        print(f"total_elements={sum(elements.values())}")
        return dict(counts=dict(counts), elements=dict(elements), total_tensors=sum(counts.values()))

root = Path('benches/m450/norm')
root.mkdir(parents=True, exist_ok=True)
(root/'summary.json').unlink(missing_ok=True)
summary = {}
for env, expected in (("QWEN", 113), ("SMOL", 61)):
    print(f"\n=== {env} ===")
    summary[env] = inspect(os.environ[env])
    if summary[env]['total_tensors'] != expected:
        raise ValueError(f"{env}: expected {expected} norm tensors")
(root/'summary.json').write_text(json.dumps(summary, indent=2))
