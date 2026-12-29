# MicroTensor

## Architecture

- MicroHs for mathematical expressions and compiler.
- Native C for CPU kernels.
- Metal for GPU execution.
- Keep model definitions functional.
- Keep mutable buffers inside the runtime.

## Environment

- Linux ARM64 Docker with Nix.
- MicroHs 0.18.5.0.
- macOS host for Metal.
- Apple M5, 24 GB unified memory.

## Development

- Inspect relevant files before editing.
- Preserve existing public APIs when practical.
- Prefer minimal changes.
- Avoid unrelated refactoring.
- Do not commit unless requested.

## Validation

- Run targeted tests first.
- Run relevant regression tests before completion.
- Preserve checkpoint bitwise correctness.
- Benchmark performance-sensitive changes.
- Avoid concurrent performance benchmarks.

## Token efficiency

- Redirect verbose build output to log files.
- Read failure excerpts and concise summaries.
- Avoid reading generated C unless necessary.
- Avoid dumping complete benchmark logs.
- Use git diff to inspect changes.
- Keep final reports concise.
