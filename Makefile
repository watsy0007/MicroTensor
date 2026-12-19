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
.PHONY: all test check bench memcheck
all: inspect-real-gguf validate-sequence validate-prefill validate-lifecycle benchmark-persistent
test: test-all-m4 test-m4363c4a
check: validate-sequence validate-prefill validate-session validate-lifecycle
	$(PYTHON) tools/validate.py --baseline "$(BASELINE)"
	$(PYTHON) tools/validate-m4363c4b.py --extended --out benches/runtime/accuracy
	./build/validate-lifecycle "$$QWEN" float
	./build/validate-lifecycle "$$QWEN" dual
	./build/validate-lifecycle "$$SMOL" float
bench: benchmark-persistent
	$(PYTHON) tools/benchmark.py
memcheck: validate-lifecycle
	bash tools/check-m454-memory.sh
