# MicroTensor

A small MicroHs inference engine with C and Apple Metal backends, GGUF loading,
quantized CPU execution, persistent KV cache and expression-to-kernel compilation.

## Build and run

Enter the existing Docker/Nix development environment and install the MicroHs
 toolchain with `make toolchain` if needed. Set `QWEN` and `SMOL` to GGUF paths.

```sh
make cpu
MT_KERNELS=generated ./build/generate-gguf "$QWEN" --prompt 'Artificial intelligence is' --steps 64 --mode dual
make check-cpu
```

Export on Docker/Nix, then build on the Apple Silicon macOS host:

```sh
make metal-export
# On macOS:
brew install pkgconf pcre2 icu4c
make metal
MT_KERNELS=generated ./build/macos/generate-gguf "$SMOL" --prompt 'Once upon a time' --steps 64 --backend metal
make check-metal
```

`MT_KERNELS=native` (default) or `generated` selects the operator implementation.
The CPU diagnostic variable `MT_GENERATED_OPS` should be unset for normal use.
The generated norm widths default to 64, 128, 576 and 1024; other model widths
may require a rebuild with `WIDTHS` including the required widths.

## Architecture

- `src/`: tensor expressions, compiler, GGUF, runtime and backend modules.
- `native/`: C kernels, Metal execution and tokenizer support.
- `app/`: generation, code generation and acceptance executables.
- `tests/`, `tools/`: correctness and performance checks.

`Makefile` is the production entry point. Historical CPU targets remain available with `make -f mk/reference/legacy.mk TARGET`.
Do not mix historical production builds with the new build in the same build tree:
old rules can overwrite the shared generated table or versioned executables.
Run `make clean` before switching back from those historical production builds.
The existing graph and regression commands remain available; test convergence
is a separate step. Metal host builds consume exported files, so rerun
`make metal-export` in Docker after changing Haskell sources or WIDTHS.

## Benchmarks

`make bench-cpu` or `bench-metal` runs the runtime A/B suite.
Preserve original and recheck logs separately before running again; the scripts
reuse their default output paths. The archive supplied for M6.5 does not contain
all M642/M643 acceptance logs, so this change does not fabricate a final baseline.

See `DESIGN.md` and `docs/` for historical design and measurements.

## Test tiers

- `make test` (alias `make graph`): incremental compiler and plan contracts, no models.
- `make smoke-cpu` / `make smoke-metal`: both models, unified plan, native/generated, 8 tokens.
- `make check-cpu` / `make check-metal`: current runtime matrix, four explicit plan configurations, full logits/reset and sequence parity. CPU also runs compiler contracts.
- `make bench-cpu` / `make bench-metal`: performance, separately.

Set `QWEN` and `SMOL` to model paths for runtime tests. Run `make cpu` or `make metal` separately to measure build time; then invoke `python3 tools/validate-runtime.py --backend cpu --suite full` (or `metal`) to measure validation alone. Each run creates a fresh directory under `benches/validation` with a `summary.json`. Use `--dry-run` to inspect the matrix without models. The old toolchain smoke is available as `make toolchain-smoke`. Historical independent reference, tokenizer and cross-backend checks remain available through their original scripts; they are not included in this runtime matrix.

`make metal-check` runs independent native Metal plan and attention contracts.
Metal requires macOS 15 or later. The three historical plan parity scripts are
replaced by `make check-cpu` and `make check-metal`.

Historical CPU generation is available only as `make -f mk/reference/legacy.mk generate-gguf-reference`. Historical Metal GGUF builds use `build/reference/macos/`; production binaries are not overwritten. `make metal-check` also runs the independent runtime, matvec, lowp and ops native tests.

## Toolchain and historical checks

Run `make toolchain-info` in the development shell to report the installed
compiler version and configured RTS path. The flake lock pins the source revision;
`MHS_VERSION` selects the installed RTS directory and can be overridden.
Historical standalone build recipes are under `mk/reference/` and must be
invoked from the repository root (for example `make -f mk/reference/m63.mk test-m63`).
They are not included by the production Makefile.
