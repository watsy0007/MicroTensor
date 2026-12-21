# Historical build rules

These rules retain independent milestone checks. Invoke them from the root
with `make -f mk/reference/legacy.mk TARGET` where applicable. They are not
included by the default production Makefile. Some targets require old fixtures,
model paths or platform-specific tools. Use a separate checkout for experiments
that share build output paths with production targets.

Current acceptance is defined by `mk/tests.mk` and the root Makefile.
