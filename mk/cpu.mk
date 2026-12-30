CP := $(OBJ_ROOT)/cpu
CPU_TARGET := $(shell $(CC) -dumpmachine 2>/dev/null)
KERNEL_FLAGS ?= -std=c99 -O3 -ffp-contract=off
CPU_ATTENTION ?= parallel
ifeq ($(filter $(CPU_ATTENTION),ordered parallel),)
$(error CPU_ATTENTION must be ordered or parallel)
endif
CPU_WARN := -std=c11 -O3 -Wall -Wextra -Werror
CPU_BPE_FLAGS = $(shell pkg-config --cflags libpcre2-8 icu-uc)
CPU_BPE_LIBS = $(shell pkg-config --libs libpcre2-8 icu-uc) $(if $(filter Darwin,$(shell uname -s)),-lc++,-lstdc++)
CPU_NAMES := projection storage session gguf_scan gguf_map quant_q8 activation_q8 cpu_features activation_extended_q8 activation_extended_dispatch forward_ops validation clock
ifneq ($(and $(findstring aarch64,$(CPU_TARGET)),$(findstring linux,$(CPU_TARGET))),)
CPU_NAMES += quant_q8_special activation_q8_special activation_extended_sdot
$(addprefix $(CP)/,cpu_features.o activation_extended_q8.o activation_extended_dispatch.o): EXTRA := -DMT_RUNTIME_ARM
$(addprefix $(CP)/,quant_q8_special.o activation_q8_special.o activation_extended_sdot.o): EXTRA := -march=armv8.2-a+dotprod+fp16
endif
CPU_OBJS := $(addprefix $(CP)/,$(addsuffix .o,$(CPU_NAMES)))
CPU_HEADERS := $(addprefix native/,projection.h gguf_scan.h gguf_map.h quant_q8.h activation_q8.h cpu_features.h activation_extended_q8.h forward_ops.h validation.h clock.h generated_kernels.h)
STORAGE := $(addprefix $(CP)/,storage.o session.o kernels.o)
STORAGE_H := $(addprefix native/,storage.h session.h kernels.h)
$(CP)/config: config-force
	$(call config,$(shell cksum mk/cpu.mk mk/microhs.mk)|$(KERNEL_FLAGS)|$(CPU_ATTENTION)|$(CC)|$(CXX)|$(CPU_TARGET)|$(shell $(CC) --version 2>/dev/null | head -1)|$(shell $(CXX) --version 2>/dev/null | head -1)|$(MHS_RTS)|$(MHS_CFLAGS)|$(CPPFLAGS)|$(LDFLAGS)|$(LDLIBS)|$(CPU_BPE_FLAGS)|$(CPU_BPE_LIBS))
$(CP)/%.o: native/%.c $(CP)/config
	@mkdir -p $(@D)
	$(CC) $(CPU_WARN) $(EXTRA) -MMD -MP -c $< -o $@
$(STORAGE): $(CP)/%.o: native/%.c $(CP)/config
	@mkdir -p $(@D)
	$(CC) $(KERNEL_FLAGS) -MMD -MP -c $< -o $@
$(CP)/validation.o: EXTRA := -fno-fast-math
$(CP)/forward_ops.o: EXTRA := -ffp-contract=off $(if $(filter ordered,$(CPU_ATTENTION)),-DMT_ATTENTION_ORDERED)
$(CP)/generation.o: EXTRA := -std=c99
$(CP)/quant_q8_special.o: native/quant_q8.c
$(CP)/activation_q8_special.o: native/activation_q8.c
$(CP)/bpe.o: native/bpe.cpp $(CP)/config
	@mkdir -p $(@D)
	pkg-config --exists libpcre2-8 icu-uc
	$(CXX) -std=c++17 -O3 -Wall -Wextra -Werror $(CPU_BPE_FLAGS) -MMD -MP -c $< -o $@
$(CP)/generated.o: $(GEN)/kernels.c $(CP)/config
	$(CC) -O3 -ffp-contract=off -MMD -MP -c $< -o $@
$(CP)/rts-main.o: $(MHS_RTS)/main.c $(CP)/config
	@mkdir -p $(@D)
	$(CC) $(MHS_CFLAGS) $(CPPFLAGS) $(RTS_FLAGS) -MMD -MP -c $< -o $@
CPU_ASM := $(wildcard $(MHS_RTS)/eval_asm.S)
ifneq ($(CPU_ASM),)
$(CP)/rts-asm.o: $(CPU_ASM) $(CP)/config
	$(CC) $(MHS_CFLAGS) $(CPPFLAGS) $(RTS_FLAGS) -MMD -MP -c $< -o $@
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
$(eval $(call cpu_app,GenerateKernels,,,$(CP)/GenerateKernels,,))
$(eval $(call cpu_app,ValidateCPU,$(CPU_HEADERS),$(GEN)/kernel_table.h,build/validate-runtime,$(CPU_OBJS) $(CP)/generated.o,))
$(eval $(call cpu_app,GenerateCPU,$(CPU_HEADERS) native/generation.h native/bpe.h,$(GEN)/kernel_table.h,build/generate-gguf,$(CPU_OBJS) $(CP)/generated.o $(CP)/generation.o $(CP)/bpe.o,$$(CPU_BPE_LIBS)))
.PHONY: cpu
cpu: build/validate-runtime build/generate-gguf
-include $(wildcard $(CP)/*.d)

$(eval $(call hs_export,$(CP)/TrainMNIST.c,TrainMNIST))
$(eval $(call cpu_app,TrainMNIST,$(STORAGE_H) native/training_io.h native/mnist.h native/clock.h,,build/train-mnist,$(STORAGE) $(CP)/training_io.o $(CP)/mnist.o $(CP)/clock.o,))

$(CP)/test-session: native/test-session.c native/session.h $(CP)/session.o
	$(CC) $(KERNEL_FLAGS) $< $(CP)/session.o -o $@

$(CP)/session-reference.o: native/session.c $(CP)/config
	$(CC) $(KERNEL_FLAGS) -DMT_DISABLE_BACKWARD_GEMM -c $< -o $@

build/train-mnist-gemm-reference: $(CP)/TrainMNIST.o $(subst session.o,session-reference.o,$(STORAGE)) $(CP)/training_io.o $(CP)/mnist.o $(CP)/clock.o $(CPU_RTS)
	$(CC) $(MHS_CFLAGS) $(CPPFLAGS) $(RTS_FLAGS) $^ $(LDFLAGS) $(RTS_LIBS) $(LDLIBS) -o $@

$(CP)/lm.o: EXTRA = $(shell pkg-config --cflags icu-uc)
$(eval $(call hs_export,$(CP)/TrainLM.c,TrainLM))
$(eval $(call cpu_app,TrainLM,$(STORAGE_H) native/training_io.h native/lm.h native/clock.h,,build/train-lm,$(STORAGE) $(CP)/training_io.o $(CP)/lm.o $(CP)/clock.o,$$(shell pkg-config --libs icu-uc)))

$(eval $(call hs_export,$(CP)/ExportLM.c,ExportLM))
$(CP)/ExportLM.c: app/TrainLM.hs
$(eval $(call cpu_app,ExportLM,$(filter-out native/generated_kernels.h,$(CPU_HEADERS)) $(STORAGE_H) native/training_io.h native/bpe.h,,build/export-lm,$(CPU_OBJS) $(CP)/kernels.o $(CP)/training_io.o $(CP)/bpe.o,$$(CPU_BPE_LIBS)))
