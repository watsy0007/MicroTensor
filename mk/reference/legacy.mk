.PHONY: toolchain smoke clean
include mk/toolchain.mk
smoke: toolchain-smoke
clean:
	rm -rf build

include mk/reference/runtime.mk
.DEFAULT_GOAL := all
BASELINE ?= benches/m451/baseline/validate-sequence
.PHONY: all test check check-fast bench memcheck
all: inspect-real-gguf validate-sequence validate-prefill validate-lifecycle benchmark-persistent
test: test-all-m4 test-m4363c4a
check: validate-sequence validate-prefill validate-session validate-lifecycle
	@test -f "$$QWEN" || { echo 'Set QWEN to a valid GGUF model'; exit 1; }
	@test -f "$$SMOL" || { echo 'Set SMOL to a valid GGUF model'; exit 1; }
	@test -x "$(BASELINE)" || { echo 'Missing baseline: $(BASELINE)'; exit 1; }
	$(PYTHON) tools/validate.py --baseline "$(BASELINE)"
check-fast: validate-sequence validate-lifecycle
	$(PYTHON) tools/validate.py --suite accuracy --basic
	$(PYTHON) tools/validate.py --suite lifecycle
bench: benchmark-persistent
	$(PYTHON) tools/benchmark.py
memcheck: validate-lifecycle
	bash tools/check-m454-memory.sh
