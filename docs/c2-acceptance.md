# C2 acceptance (historical procedure)

See [recorded results](history/C2.md). M8.4 adds a ninth runtime job per backend.

Run from the repository root with the existing Docker/Nix toolchain and model
configuration. Keep the same model files and WIDTHS as the pre-C2 baseline.

## Docker / Nix

```sh
make clean
make test
make -j4 cpu
make smoke-cpu
make check-cpu
make metal-export
```

## Apple Silicon host

Use the exported build directory from Docker. Do not run `make clean` here
because it deletes the exported sources and RTS as well.

```sh
make -j4 metal
make metal-check
make smoke-metal
make check-metal
```

## Evidence

Keep fresh CPU and Metal full-suite `summary.json` files under
`benches/validation`, along with the command logs and tested Git commit.
Check each command's exit status and each summary's status. A historical PASS
is not evidence for the current revision.

For generated-code parity, build the pre-C2 commit in a separate checkout with
identical MicroHs, WIDTHS and build options. Compare
`build/obj/cpu/generated/kernels.c` and
`build/obj/cpu/generated/kernel_table.h` with the C2 outputs. Investigate any
changes rather than assuming numerical equivalence. Runtime parity is a
separate requirement. No full historical performance sweep is required.
