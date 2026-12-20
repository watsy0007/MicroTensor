MO := build/macos
MP := $(C1)/metal
MR := $(MO)/runtime
METAL_CC := xcrun --sdk macosx clang
METAL_CXX := xcrun --sdk macosx clang++
METAL_FLAGS := -arch arm64 -O3 -D__MHS__ -pthread -I$(MR) -I$(MR)/unix
METAL_HEADERS := $(addprefix native/,metal_plan.h gguf_map.h gguf_scan.h quant_q8.h validation.h generated_kernels.h)
METAL_OBJS := $(addprefix $(MP)/,gguf_map.o gguf_scan.o quant_q8.o validation.o clock_m455.o metal-plan.o)
PKG_CONFIG ?= pkg-config
BREW_PKG_PATH = $(shell if command -v brew >/dev/null 2>&1; then for f in icu4c pcre2; do p=$$(brew --prefix $$f 2>/dev/null) || continue; if test -d "$$p/lib/pkgconfig"; then printf '%s:' "$$p/lib/pkgconfig"; fi; done; fi)
TOKENIZER_PKG_PATH = $(PKG_CONFIG_PATH)$(if $(and $(PKG_CONFIG_PATH),$(BREW_PKG_PATH)),:)$(patsubst %:,%,$(BREW_PKG_PATH))
TOKENIZER_PKG = env PKG_CONFIG_PATH="$(TOKENIZER_PKG_PATH)" $(PKG_CONFIG)
METAL_BPE_FLAGS = $(shell $(TOKENIZER_PKG) --cflags libpcre2-8 icu-uc)
METAL_BPE_LIBS = $(shell $(TOKENIZER_PKG) --libs libpcre2-8 icu-uc)
.PHONY: metal-export metal c1-export-runtime
metal-export: $(METAL_GEN)/kernel_table.h $(MO)/m642-metal.c $(MO)/generate-gguf-m643.c c1-export-runtime
c1-export-runtime:
	@test -n "$$MHS_SOURCE" || { echo 'Enter nix develop first'; exit 1; }
	$(PYTHON) tools/sync-metal-runtime.py "$$MHS_SOURCE/src/runtime" $(MR)
$(MP)/config: c1-force
	$(call config,$(shell cksum mk/metal.mk)|$(METAL_CC)|$(shell $(METAL_CC) --version 2>/dev/null | head -1)|$(shell xcrun --sdk macosx --show-sdk-path 2>/dev/null)|$(METAL_FLAGS)|$(METAL_BPE_FLAGS)|$(METAL_BPE_LIBS))
$(MP)/%.o: native/%.c $(MP)/config
	@mkdir -p $(@D)
	$(METAL_CC) $(METAL_FLAGS) -MMD -MP -c $< -o $@
$(MP)/metal-plan.o: native/metal_plan.m $(MP)/config
	@mkdir -p $(@D)
	$(METAL_CC) -arch arm64 -O3 -Wall -Wextra -fobjc-arc -Inative -MMD -MP -c $< -o $@
$(MP)/bpe.o: native/bpe.cpp $(MP)/config
	@mkdir -p $(@D)
	$(TOKENIZER_PKG) --exists libpcre2-8 icu-uc
	$(METAL_CXX) -arch arm64 -std=c++17 -O3 $(METAL_BPE_FLAGS) -MMD -MP -c $< -o $@
$(MP)/rts-%.o: $(MR)/%.c $(MP)/config
	@mkdir -p $(@D)
	$(METAL_CC) $(METAL_FLAGS) -MMD -MP -c $< -o $@
METAL_ASM := $(wildcard $(MR)/eval_asm.S)
ifneq ($(METAL_ASM),)
$(MP)/rts-asm.o: $(METAL_ASM) $(MP)/config
	$(METAL_CC) $(METAL_FLAGS) -c $< -o $@
endif
METAL_RTS := $(MP)/rts-main.o $(MP)/rts-eval.o $(if $(METAL_ASM),$(MP)/rts-asm.o)
define metal_app
$(MP)/$(1).o: $(MO)/$(1).c $(METAL_HEADERS) $(2) $(METAL_GEN)/kernel_table.h $(MP)/config
	@mkdir -p $$(@D)
	$$(METAL_CC) $$(METAL_FLAGS) -DMT642_METAL -I$(METAL_GEN) $$(foreach h,$(METAL_HEADERS) $(2),-include $$(h)) -MMD -MP -c $$< -o $$@
$(MO)/$(1): $(MP)/$(1).o $(METAL_OBJS) $(METAL_RTS) $(3) $(MP)/config
	$$(METAL_CC) $$(METAL_FLAGS) $$(filter %.o,$$^) $(4) -framework Foundation -framework Metal -lm -o $$@.tmp
	mv $$@.tmp $$@
endef
$(eval $(call metal_app,m642-metal,native/clock_m455.h,,))
$(eval $(call metal_app,generate-gguf-m643,native/generation.h native/bpe.h,$(MP)/generation.o $(MP)/bpe.o,$$(METAL_BPE_LIBS) -lc++))
metal: $(MO)/m642-metal $(MO)/generate-gguf-m643
	@cmp -s $(MO)/generate-gguf-m643 $(MO)/generate-gguf || cp $(MO)/generate-gguf-m643 $(MO)/generate-gguf
-include $(wildcard $(MP)/*.d)
