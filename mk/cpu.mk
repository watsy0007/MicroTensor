CP := $(C1)/cpu
CPU_TARGET := $(shell $(CC) -dumpmachine 2>/dev/null)
KERNEL_FLAGS ?= -std=c99 -O3 -ffp-contract=off
CPU_WARN := -std=c11 -O3 -Wall -Wextra -Werror
CPU_BPE_FLAGS = $(shell pkg-config --cflags libpcre2-8 icu-uc)
CPU_BPE_LIBS = $(shell pkg-config --libs libpcre2-8 icu-uc) $(if $(filter Darwin,$(shell uname -s)),-lc++,-lstdc++)
CPU_NAMES := gguf_scan gguf_map quant_q8 activation_q8 cpu_features activation_extended_q8 activation_extended_dispatch forward_ops validation clock_m455
ifneq ($(and $(findstring aarch64,$(CPU_TARGET)),$(findstring linux,$(CPU_TARGET))),)
CPU_NAMES += quant_q8_special activation_q8_special activation_extended_sdot
$(addprefix $(CP)/,cpu_features.o activation_extended_q8.o activation_extended_dispatch.o): EXTRA := -DMT_RUNTIME_ARM
$(addprefix $(CP)/,quant_q8_special.o activation_q8_special.o activation_extended_sdot.o): EXTRA := -march=armv8.2-a+dotprod+fp16
endif
CPU_OBJS := $(addprefix $(CP)/,$(addsuffix .o,$(CPU_NAMES)))
CPU_HEADERS := $(addprefix native/,gguf_scan.h gguf_map.h quant_q8.h activation_q8.h cpu_features.h activation_extended_q8.h forward_ops.h validation.h clock_m455.h generated_kernels.h)
STORAGE := $(addprefix $(CP)/,storage.o session.o kernels.o)
STORAGE_H := $(addprefix native/,storage.h session.h kernels.h)
$(CP)/config: c1-force
	$(call config,$(shell cksum mk/cpu.mk mk/microhs.mk)|$(KERNEL_FLAGS)|$(CC)|$(CXX)|$(CPU_TARGET)|$(shell $(CC) --version 2>/dev/null | head -1)|$(shell $(CXX) --version 2>/dev/null | head -1)|$(MHS_RTS)|$(MHS_CFLAGS)|$(CPPFLAGS)|$(LDFLAGS)|$(LDLIBS)|$(CPU_BPE_FLAGS)|$(CPU_BPE_LIBS))
$(CP)/%.o: native/%.c $(CP)/config
	@mkdir -p $(@D)
	$(CC) $(CPU_WARN) $(EXTRA) -MMD -MP -c $< -o $@
$(STORAGE): $(CP)/%.o: native/%.c $(CP)/config
	@mkdir -p $(@D)
	$(CC) $(KERNEL_FLAGS) -MMD -MP -c $< -o $@
$(CP)/validation.o: EXTRA := -fno-fast-math
$(CP)/forward_ops.o: EXTRA := -ffp-contract=off
$(CP)/generation.o: EXTRA := -std=c99
$(CP)/quant_q8_special.o: native/quant_q8.c
$(CP)/activation_q8_special.o: native/activation_q8.c
$(CP)/bpe.o: native/bpe.cpp $(CP)/config
	@mkdir -p $(@D)
	pkg-config --exists libpcre2-8 icu-uc
	$(CXX) -std=c++17 -O3 -Wall -Wextra -Werror $(CPU_BPE_FLAGS) -MMD -MP -c $< -o $@
$(CP)/generated.o: $(GEN)/m642.c $(CP)/config
	$(CC) -O3 -ffp-contract=off -MMD -MP -c $< -o $@
$(CP)/rts-main.o: $(MHS_RTS)/main.c $(CP)/config
	@mkdir -p $(@D)
	$(CC) $(MHS_CFLAGS) $(CPPFLAGS) $(RTS_FLAGS) -MMD -MP -c $< -o $@
CPU_ASM := $(wildcard $(MHS_RTS)/eval_asm.S)
ifneq ($(CPU_ASM),)
$(CP)/rts-asm.o: $(CPU_ASM) $(CP)/config
	$(CC) $(MHS_CFLAGS) $(CPPFLAGS) $(RTS_FLAGS) -c $< -o $@
endif
CPU_RTS := $(CP)/rts-main.o $(MHS_RTS)/eval.o $(if $(CPU_ASM),$(CP)/rts-asm.o)
define cpu_app
$(CP)/$(1).o: $(CP)/$(1).c $(2) $(CP)/config $(3)
	$$(CC) $$(MHS_CFLAGS) $$(CPPFLAGS) $$(RTS_FLAGS) $(if $(3),-I$(GEN)) $$(foreach h,$(2),-include $$(h)) -MMD -MP -c $$< -o $$@
$(4): $(CP)/$(1).o $(5) $$(CPU_RTS) $(CP)/config
	@mkdir -p $$(@D)
	$$(CC) $$(MHS_CFLAGS) $$(CPPFLAGS) $$(RTS_FLAGS) $$(filter %.o,$$^) $$(LDFLAGS) $$(RTS_LIBS) $$(LDLIBS) $(6) -o $$@.tmp
	mv $$@.tmp $$@
endef
$(eval $(call cpu_app,GenerateM642,$(STORAGE_H),,$(CP)/GenerateM642,$(STORAGE),))
$(eval $(call cpu_app,M642CPU,$(CPU_HEADERS),$(GEN)/kernel_table.h,build/m642-cpu,$(CPU_OBJS) $(CP)/generated.o,))
$(eval $(call cpu_app,GenerateGGUFM643,$(CPU_HEADERS) native/generation.h native/bpe.h,$(GEN)/kernel_table.h,build/generate-gguf-m643,$(CPU_OBJS) $(CP)/generated.o $(CP)/generation.o $(CP)/bpe.o,$$(CPU_BPE_LIBS)))
.PHONY: cpu
cpu: build/m642-cpu build/generate-gguf-m643
	@cmp -s build/generate-gguf-m643 build/generate-gguf || cp build/generate-gguf-m643 build/generate-gguf
-include $(wildcard $(CP)/*.d)
