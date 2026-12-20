.DEFAULT_GOAL := help
PYTHON ?= python3
.PHONY: help all cpu metal-export metal clean toolchain graph check-cpu check-metal bench-cpu bench-metal metal-check legacy smoke
help:
	@printf '%s\n' 'cpu          Build CPU generation and acceptance' 'metal-export Export Metal C and RTS in Docker/Nix' 'metal        Build exported Metal programs on macOS' 'check-cpu / check-metal  Existing regression suites' 'graph        Existing compiler regression' 'bench-cpu / bench-metal  Existing benchmarks' 'legacy       Historical rules: make -f mk/legacy.mk TARGET' 'clean        Remove build outputs'
all: cpu
ifneq ($(filter metal check-metal bench-metal,$(MAKECMDGOALS)),)
ifneq ($(filter cpu all check-cpu bench-cpu metal-export,$(MAKECMDGOALS)),)
$(error Run CPU/export and Metal host builds in separate make invocations)
endif
endif
include mk/build-common.mk
include mk/cpu.mk
include mk/metal.mk
clean:
	rm -rf build
toolchain:
	$(MAKE) -f mk/legacy.mk toolchain
smoke:
	$(MAKE) -f mk/legacy.mk smoke
legacy:
	@echo 'Use make -f mk/legacy.mk TARGET'
graph:
	$(MAKE) -f mk/compiler.mk build-m64
	./build/test-m64 +RTS -H20M -RTS
check-cpu: cpu
	env MT_GENERATED_OPS=all $(PYTHON) tools/validate-m642.py --backend cpu
	$(PYTHON) tools/validate-m643.py --backend cpu
	$(MAKE) graph
check-metal: metal
	$(PYTHON) tools/validate-m642.py --backend metal
	$(PYTHON) tools/validate-m643.py --backend metal
bench-cpu: cpu
	env MT_GENERATED_OPS=all $(PYTHON) tools/benchmark-m642.py --backend cpu
bench-metal: metal
	$(PYTHON) tools/benchmark-m642.py --backend metal
metal-check:
	$(MAKE) -f Makefile.m53 metal-plan-check
	$(MAKE) -f Makefile.m525 metal-attention-check
