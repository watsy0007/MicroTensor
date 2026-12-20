# MicroTensor

A small MicroHs inference engine with C and Apple Metal backends, GGUF loading,
quantized CPU execution, persistent KV cache and expression-to-kernel compilation.

## Build and run

Enter the existing Docker/Nix development environment and install the MicroHs
 toolchain with `make toolchain` if needed. Set `QWEN` and `SMOL` to GGUF paths.

```sh
make -f Makefile.runtime cpu
MT_KERNELS=generated ./build/generate-gguf "$QWEN" --prompt 'Artificial intelligence is' --steps 64 --mode dual
make -f Makefile.runtime check-cpu
```

Export on Docker/Nix, then build on the Apple Silicon macOS host:

```sh
make -f Makefile.runtime metal-export
# On macOS:
brew install pkgconf pcre2 icu4c
make -f Makefile.runtime metal
MT_KERNELS=generated ./build/macos/generate-gguf "$SMOL" --prompt 'Once upon a time' --steps 64 --backend metal
make -f Makefile.runtime check-metal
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

`Makefile.runtime` is the supported M6 workflow. The active compiler and generated Metal build rules live in `mk/compiler.mk`
and `mk/generated-metal.mk`. Older standalone regression makefiles and M5
entry points remain available for baseline reproduction.
Running a legacy build may overwrite the canonical executable; rebuild via
`Makefile.runtime` before using M6. The versioned M643 binaries remain available.

## Benchmarks

`make -f Makefile.runtime bench-cpu` or `bench-metal` runs the M642 A/B suite.
Preserve original and recheck logs separately before running again; the scripts
reuse their default output paths. The archive supplied for M6.5 does not contain
all M642/M643 acceptance logs, so this change does not fabricate a final baseline.

See `DESIGN.md` and `docs/` for historical design and measurements.
