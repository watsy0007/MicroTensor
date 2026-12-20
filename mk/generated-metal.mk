include Makefile.m54

.PHONY: build-m642-metal
build-m642-metal:
	$(CC) -arch arm64 -O3 -Wall -Wextra -fobjc-arc -Inative -c native/metal_plan.m -o $(OUT)/metal-plan.o
	$(CC) $(FLAGS) -c $(RTS)/eval.c -o $(OUT)/eval.o
	$(CC) $(FLAGS) $(HEADERS54) -DMT_BACKEND_METAL -Ibuild/generated -include native/generated_kernels.h -include native/clock.h -c $(OUT)/validate-runtime.c -o $(OUT)/validate-runtime.o
	$(CC) $(FLAGS) $(RTS)/main.c $(OUT)/eval.o $(wildcard $(RTS)/eval_asm.S) $(OUT)/validate-runtime.o $(OUT)/metal-plan.o $(NATIVE54) native/clock.c -framework Foundation -framework Metal -lm -o $(OUT)/validate-runtime

PKG_CONFIG ?= pkg-config
# Respect explicit paths; append Homebrew keg-only paths when available.
BREW_PKG_PATH := $(shell if command -v brew >/dev/null 2>&1; then for f in icu4c pcre2; do p=$$(brew --prefix $$f 2>/dev/null) || continue; if test -d "$$p/lib/pkgconfig"; then printf '%s:' "$$p/lib/pkgconfig"; fi; done; fi)
TOKENIZER_PKG_PATH := $(PKG_CONFIG_PATH)$(if $(and $(PKG_CONFIG_PATH),$(BREW_PKG_PATH)),:)$(patsubst %:,%,$(BREW_PKG_PATH))
TOKENIZER_PKG = env PKG_CONFIG_PATH="$(TOKENIZER_PKG_PATH)" $(PKG_CONFIG)
.PHONY: build-m643-metal
build-m643-metal: build-m642-metal
	$(TOKENIZER_PKG) --exists libpcre2-8 icu-uc
	xcrun --sdk macosx clang++ -arch arm64 -std=c++17 -O3 $(shell $(TOKENIZER_PKG) --cflags libpcre2-8 icu-uc) -c native/bpe.cpp -o $(OUT)/bpe.o
	$(CC) $(FLAGS) $(HEADERS54) -DMT_BACKEND_METAL -Ibuild/generated -include native/generated_kernels.h -include native/generation.h -include native/bpe.h -c $(OUT)/generate-gguf.c -o $(OUT)/generate-gguf.o
	$(CC) $(FLAGS) $(RTS)/main.c $(OUT)/eval.o $(wildcard $(RTS)/eval_asm.S) $(OUT)/generate-gguf.o $(OUT)/metal-plan.o $(NATIVE54) native/generation.c $(OUT)/bpe.o $(shell $(TOKENIZER_PKG) --libs libpcre2-8 icu-uc) -lc++ -framework Foundation -framework Metal -lm -o $(OUT)/generate-gguf
