.PHONY: toolchain toolchain-smoke toolchain-info
# Install using upstream's supported installer, outside the immutable Nix store.
toolchain:
	@test -n "$$MHS_SOURCE" || (echo 'Enter nix develop first'; exit 1)
	@set -eu; tmp=$$(mktemp -d); trap 'rm -rf "$$tmp"' EXIT; \
	  cp -R "$$MHS_SOURCE/." "$$tmp/"; chmod -R u+w "$$tmp"; \
	  $(MAKE) -C "$$tmp" install; \
	  mkdir -p "$$HOME/.mcabal"; printf '%s\n' "$$MHS_SOURCE" > "$$HOME/.mcabal/microtensor-source"
toolchain-smoke:
	@test "$$(cat "$$HOME/.mcabal/microtensor-source" 2>/dev/null)" = "$$MHS_SOURCE" || (echo 'Run make toolchain for this source first'; exit 1)
	mkdir -p build
	$(MHS) -isrc -iapp Main -obuild/toolchain-smoke
	./build/toolchain-smoke

toolchain-info:
	@command -v $(MHS)
	@$(MHS) --version
	@printf "%s\n" "MHS_VERSION=$(MHS_VERSION)" "MHS_RTS=$(MHS_RTS)" "MHS_SOURCE=$$MHS_SOURCE"
	@test -f "$(MHS_RTS)/mhsffi.h" || { echo "Configured RTS missing; set MHS_VERSION or MHS_RTS"; exit 1; }
