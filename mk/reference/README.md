# Historical build rules

These rules retain independent milestone checks. Invoke them from the root
with `make -f mk/reference/legacy.mk TARGET` where applicable. They are not
included by the default production Makefile. Some targets require old fixtures,
model paths or platform-specific tools. Use a separate checkout for experiments
that share build output paths with production targets.

Current acceptance is defined by `mk/tests.mk` and the root Makefile.

The M1.1 and M1.2 CPU implementations and their test drivers live in
`mk/reference/src` and `mk/reference/tests`. Only the two historical targets
add those directories to the MicroHs search path. Run both from the root
with `make -f mk/reference/legacy.mk test-m11 test-m12`.
