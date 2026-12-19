.PHONY: toolchain smoke clean
# Install using upstream's supported installer, outside the immutable Nix store.
toolchain:
	@test -n "$$MHS_SOURCE" || (echo 'Enter nix develop first'; exit 1)
	@set -eu; tmp=$$(mktemp -d); trap 'rm -rf "$$tmp"' EXIT; \
	  cp -R "$$MHS_SOURCE/." "$$tmp/"; chmod -R u+w "$$tmp"; \
	  $(MAKE) -C "$$tmp" install; \
	  mkdir -p "$$HOME/.mcabal"; printf '%s\n' "$$MHS_SOURCE" > "$$HOME/.mcabal/microtensor-source"
smoke:
	@test "$$(cat "$$HOME/.mcabal/microtensor-source" 2>/dev/null)" = "$$MHS_SOURCE" || (echo 'Run make toolchain for this source first'; exit 1)
	mkdir -p build
	mhs -iapp Main -obuild/smoke
	./build/smoke
clean:
	rm -rf build

include mk/runtime.mk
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
