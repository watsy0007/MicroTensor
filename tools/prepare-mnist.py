"""Fetch missing IDX files and verify the decompressed MNIST data."""
import argparse
import gzip
import hashlib
from pathlib import Path
from tempfile import TemporaryDirectory
from urllib.request import urlopen

BASE = "https://storage.googleapis.com/cvdf-datasets/mnist/"
FILES = {
    "train-images-idx3-ubyte": "ba891046e6505d7aadcbbe25680a0738ad16aec93bde7f9b65e87a2fc25776db",
    "train-labels-idx1-ubyte": "65a50cbbf4e906d70832878ad85ccda5333a97f0f4c3dd2ef09a8a9eef7101c5",
    "t10k-images-idx3-ubyte": "0fa7898d509279e482958e8ce81c8e77db3f2f8254e26661ceb7762c4d494ce7",
    "t10k-labels-idx1-ubyte": "ff7bcfd416de33731a308c3f266cc351222c34898ecbeaf847f06e48f7ec33f2",
}


def verify(path, expected):
    h = hashlib.sha256()
    with path.open("rb") as f:
        while chunk := f.read(1 << 20):
            h.update(chunk)
    if h.hexdigest() != expected:
        raise ValueError(f"MNIST checksum mismatch for {path}")


def prepare(root):
    root.mkdir(parents=True, exist_ok=True)
    for name, digest in FILES.items():
        dest = root / name
        gz = root / (name + ".gz")
        if not dest.exists():
            with TemporaryDirectory(dir=root) as tmp:
                raw = Path(tmp) / name
                source = gz.open("rb") if gz.exists() else urlopen(BASE + gz.name, timeout=60)
                with source, gzip.GzipFile(fileobj=source, mode="rb") as f:
                    with raw.open("wb") as out:
                        while chunk := f.read(1 << 20):
                            if out.tell() + len(chunk) > 47040016:
                                raise ValueError(f"oversized IDX file {name}")
                            out.write(chunk)
                verify(raw, digest)
                raw.replace(dest)
        else:
            verify(dest, digest)
        print(f"{name} SHA256 PASS")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("directory", nargs="?", type=Path, default=Path("models/mnist"))
    prepare(parser.parse_args().directory)
