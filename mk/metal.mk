METAL_AV ?= serial
ifeq ($(METAL_AV),parallel)
METAL_AV_FLAGS := -DMT_METAL_PARALLEL_AV
else ifneq ($(METAL_AV),serial)
$(error METAL_AV must be serial or parallel)
endif
MO := build/macos
MP := $(OBJ_ROOT)/metal
MR := $(MO)/runtime
METAL_CC := xcrun --sdk macosx clang
METAL_CXX := xcrun --sdk macosx clang++
METAL_FLAGS := -arch arm64 -O3 -D__MHS__ -pthread -I$(MR) -I$(MR)/unix
METAL_HEADERS := $(addprefix native/,metal_plan.h gguf_map.h gguf_scan.h quant_q8.h validation.h generated_kernels.h)
METAL_OBJS := $(addprefix $(MP)/,gguf_map.o gguf_scan.o quant_q8.o validation.o clock.o metal-plan.o)
PKG_CONFIG ?= pkg-config
BREW_PKG_PATH = $(shell if command -v brew >/dev/null 2>&1; then for f in icu4c pcre2; do p=$$(brew --prefix $$f 2>/dev/null) || continue; if test -d "$$p/lib/pkgconfig"; then printf '%s:' "$$p/lib/pkgconfig"; fi; done; fi)
TOKENIZER_PKG_PATH = $(PKG_CONFIG_PATH)$(if $(and $(PKG_CONFIG_PATH),$(BREW_PKG_PATH)),:)$(patsubst %:,%,$(BREW_PKG_PATH))
TOKENIZER_PKG = env PKG_CONFIG_PATH="$(TOKENIZER_PKG_PATH)" $(PKG_CONFIG)
METAL_BPE_FLAGS = $(shell $(TOKENIZER_PKG) --cflags libpcre2-8 icu-uc)
METAL_BPE_LIBS = $(shell $(TOKENIZER_PKG) --libs libpcre2-8 icu-uc)
.PHONY: metal-export metal export-runtime
metal-export: $(METAL_GEN)/kernel_table.h $(MO)/validate-runtime.c $(MO)/generate-gguf.c export-runtime
export-runtime:
	@test -n "$$MHS_SOURCE" || { echo 'Enter nix develop first'; exit 1; }
	$(PYTHON) tools/sync-metal-runtime.py "$$MHS_SOURCE/src/runtime" $(MR)
$(MP)/config: config-force
	$(call config,$(shell cksum mk/metal.mk)|$(METAL_CC)|$(shell $(METAL_CC) --version 2>/dev/null | head -1)|$(shell xcrun --sdk macosx --show-sdk-path 2>/dev/null)|$(METAL_FLAGS)|$(METAL_AV_FLAGS)|$(METAL_BPE_FLAGS)|$(METAL_BPE_LIBS))
$(MP)/%.o: native/%.c $(MP)/config
	@mkdir -p $(@D)
	$(METAL_CC) $(METAL_FLAGS) -MMD -MP -c $< -o $@
$(MP)/projection-source.h: native/projection.metal mk/metal.mk
	@mkdir -p $(@D)
	$(PYTHON) -c 'import json,sys; print("#define MT_PROJECTION_SOURCE " + json.dumps(open(sys.argv[1]).read()))' $< > $@.tmp
	mv $@.tmp $@
$(MP)/metal-plan.o: native/metal_plan.m $(MP)/config $(MP)/projection-source.h
	@mkdir -p $(@D)
	$(METAL_CC) -arch arm64 -O3 -Wall -Wextra -fobjc-arc $(METAL_AV_FLAGS) -include $(MP)/projection-source.h -Inative -MMD -MP -c $< -o $@
$(MP)/bpe.o: native/bpe.cpp $(MP)/config
	@mkdir -p $(@D)
	$(TOKENIZER_PKG) --exists libpcre2-8 icu-uc
	$(METAL_CXX) -arch arm64 -std=c++17 -O3 $(METAL_BPE_FLAGS) -MMD -MP -c $< -o $@
$(MP)/rts-%.o: $(MR)/%.c $(MP)/config
	@mkdir -p $(@D)
	$(METAL_CC) $(METAL_FLAGS) -MMD -MP -c $< -o $@
METAL_ASM := $(wildcard $(MR)/eval_asm.S)
ifneq ($(METAL_ASM),)
# The dispatcher can stay unchanged while the included ARM64 code and tags change.
$(MP)/rts-asm.o: $(METAL_ASM) $(MP)/config
	$(METAL_CC) $(METAL_FLAGS) -MMD -MP -c $< -o $@
endif
METAL_RTS := $(MP)/rts-main.o $(MP)/rts-eval.o $(if $(METAL_ASM),$(MP)/rts-asm.o)
define metal_app
$(MP)/$(1).o: $(MO)/$(1).c $(METAL_HEADERS) $(2) $(METAL_GEN)/kernel_table.h $(MP)/config
	@mkdir -p $$(@D)
	$$(METAL_CC) $$(METAL_FLAGS) -DMT_BACKEND_METAL -I$(METAL_GEN) $$(foreach h,$(METAL_HEADERS) $(2),-include $$(h)) -MMD -MP -c $$< -o $$@
$(MO)/$(1): $(MP)/$(1).o $(METAL_OBJS) $(METAL_RTS) $(3) $(MP)/config
	$$(METAL_CC) $$(METAL_FLAGS) $$(filter %.o,$$^) $(4) -framework Foundation -framework Metal -lm -o $$@.tmp
	mv $$@.tmp $$@
endef
$(eval $(call metal_app,validate-runtime,native/clock.h,,))
$(eval $(call metal_app,generate-gguf,native/generation.h native/bpe.h,$(MP)/generation.o $(MP)/bpe.o,$$(METAL_BPE_LIBS) -lc++))
metal: $(MO)/validate-runtime $(MO)/generate-gguf
-include $(wildcard $(MP)/*.d)

# Independent native contracts; no MicroHs export or model files required.
.PHONY: metal-check
metal-check: $(MP)/metal-plan-test $(MP)/metal-attention-test
	./$(MP)/metal-plan-test
	./$(MP)/metal-attention-test
$(MP)/metal-plan-test: tools/metal_plan_test.c $(MP)/metal-plan.o $(MP)/config
	$(METAL_CC) -arch arm64 -O3 -Wall -Wextra -Inative $(filter %.c %.o,$^) -framework Foundation -framework Metal -o $@
$(MP)/metal-attention.o: native/metal_attention.m native/metal_attention.h native/metal_runtime.m native/metal_runtime.h $(MP)/config
	@mkdir -p $(@D)
	$(METAL_CC) -arch arm64 -O3 -Wall -Wextra -fobjc-arc -Inative -MMD -MP -c $< -o $@
$(MP)/metal-attention-test: tools/metal_attention_test.c $(MP)/metal-attention.o $(MP)/config
	$(METAL_CC) -arch arm64 -O3 -Wall -Wextra -Inative $(filter %.c %.o,$^) -framework Foundation -framework Metal -o $@
$(MP)/metal-plan-test: native/metal_plan.h
$(MP)/metal-attention-test: native/metal_attention.h native/metal_runtime.h

# Independent reference kernels, each linked separately because the implementations
# include metal_runtime.m directly.
METAL_REFERENCE_TESTS := $(addprefix $(MP)/metal-,$(addsuffix -test,runtime matvec lowp ops))
.SECONDARY: $(patsubst %-test,%.o,$(METAL_REFERENCE_TESTS))
metal-check: metal-reference-check
.PHONY: metal-reference-check
metal-reference-check: $(METAL_REFERENCE_TESTS)
	@set -e; for test in $^; do ./$$test; done
$(MP)/metal-%.o: native/metal_%.m native/metal_%.h native/metal_runtime.m native/metal_runtime.h $(MP)/config
	@mkdir -p $(@D)
	$(METAL_CC) -arch arm64 -O3 -Wall -Wextra -fobjc-arc -Inative -MMD -MP -c $< -o $@
$(MP)/metal-%-test: tools/metal_%_test.c $(MP)/metal-%.o native/metal_%.h native/metal_runtime.h $(MP)/config
	$(METAL_CC) -arch arm64 -O3 -Wall -Wextra -Inative $(filter %.c %.o,$^) -framework Foundation -framework Metal -o $@

# Build both training paths in the same executable for paired comparisons.
ifneq ($(filter metal-export,$(MAKECMDGOALS)),)
$(eval $(call hs_export,$(MO)/train-mnist.c,TrainMNIST))
$(eval $(call hs_export,$(MO)/train-lm.c,TrainLM))
endif
metal-export: $(MO)/train-mnist.c $(MO)/train-lm.c
.PHONY: metal-training
metal-training: $(MO)/train-mnist
$(MP)/train-mnist.o: $(MO)/train-mnist.c $(STORAGE_H) native/training_io.h native/mnist.h native/clock.h $(MP)/config
	$(METAL_CC) $(METAL_FLAGS) $(foreach h,$(filter %.h,$^),-include $(h)) -c $< -o $@
$(MP)/training-source.h: native/metal_training.metal native/training_matmul.h native/training_ops.h mk/metal.mk
	@mkdir -p $(@D)
	$(PYTHON) -c 'import json,sys; print("#define MT_TRAINING_SOURCE " + json.dumps("\n".join(open(p).read() for p in sys.argv[1:])))' $(filter %.metal %.h,$^) > $@.tmp
	mv $@.tmp $@
$(MP)/metal-training-runtime.o: native/metal_training_runtime.m native/metal_training.h native/storage.h native/training_silu_index.h $(MP)/training-source.h $(MP)/config
	$(METAL_CC) -arch arm64 -O3 -Wall -Wextra -fobjc-arc -include $(MP)/training-source.h -c $< -o $@
$(MP)/metal-training.o: native/metal_training.m native/metal_training.h native/training_matmul.h native/training_ops.h native/training_io.h native/storage.h native/clock.h $(MP)/config
	$(METAL_CC) -arch arm64 -O3 -Wall -Wextra -fobjc-arc -c $< -o $@
TRAIN_NATIVE := $(addprefix $(MP)/,storage.o session.o kernels.o training_io.o mnist.o)
$(TRAIN_NATIVE): $(MP)/%.o: native/%.c $(MP)/config
	$(METAL_CC) $(METAL_FLAGS) -ffp-contract=off -DMT_TRAIN_METAL -MMD -MP -c $< -o $@
TRAIN_COMMON := $(MP)/session.o $(MP)/kernels.o $(MP)/training_io.o $(MP)/clock.o $(MP)/metal-training.o $(MP)/metal-training-runtime.o $(METAL_RTS)
TRAIN_OBJECTS := $(MP)/train-mnist.o $(MP)/storage.o $(MP)/mnist.o $(TRAIN_COMMON)
.PHONY: metal-training-finite
metal-training-finite: metal-training $(MO)/train-mnist-scalar-check
$(MP)/storage-scalar-check.o: native/storage.c $(MP)/config
	$(METAL_CC) $(METAL_FLAGS) -ffp-contract=off -DMT_TRAIN_METAL -DMT_DISABLE_FINITE_NEON -MMD -MP -c $< -o $@
$(MO)/train-mnist: $(TRAIN_OBJECTS)
$(MO)/train-mnist-scalar-check: $(subst /storage.o,/storage-scalar-check.o,$(TRAIN_OBJECTS))
.PHONY: metal-training-adam
metal-training-adam: metal-training $(MO)/train-mnist-gather
$(MP)/storage-gather.o: native/storage.c $(MP)/config
	$(METAL_CC) $(METAL_FLAGS) -ffp-contract=off -DMT_TRAIN_METAL -DMT_DISABLE_ADAM_TRANSPOSE -MMD -MP -c $< -o $@
$(MO)/train-mnist-gather: $(subst /storage.o,/storage-gather.o,$(TRAIN_OBJECTS))
.PHONY: metal-training-fusion
metal-training-fusion: metal-training $(MO)/train-mnist-postfix
$(MP)/storage-postfix.o: native/storage.c $(MP)/config
	$(METAL_CC) $(METAL_FLAGS) -ffp-contract=off -DMT_TRAIN_METAL -DMT_DISABLE_TRAIN_FUSION -MMD -MP -c $< -o $@
$(MO)/train-mnist-postfix: $(subst /storage.o,/storage-postfix.o,$(TRAIN_OBJECTS))
$(MO)/train-mnist $(MO)/train-mnist-scalar-check $(MO)/train-mnist-gather $(MO)/train-mnist-postfix:
	$(METAL_CC) $(METAL_FLAGS) $^ -framework Foundation -framework Metal -lm -o $@

# Compile the CPU oracle without MT_TRAIN_METAL, regardless of the environment.
.PHONY: metal-training-check
metal-training-check: $(MP)/metal-training-test
	./$<
$(MP)/metal-training-test: tools/metal_training_test.m native/test-training-matmul.h native/training_ops.h native/test-training-ops.h $(MP)/metal-training-runtime.o native/storage.c native/session.c native/storage.h native/session.h native/metal_training.h native/training_silu_index.h
	$(METAL_CC) -arch arm64 -O3 -Wall -Wextra -ffp-contract=off -fobjc-arc -Inative $(filter %.m %.c %.o,$^) -framework Foundation -framework Metal -lm -o $@

# Isolate the generic matrix dispatch from MNIST and the standalone CPU oracle.
.PHONY: metal-training-lm
metal-training-lm: $(MO)/train-lm
$(MP)/train-lm.o: $(MO)/train-lm.c $(STORAGE_H) native/training_io.h native/lm.h native/clock.h $(MP)/config
	$(METAL_CC) $(METAL_FLAGS) $(foreach h,$(filter %.h,$^),-include $(h)) -c $< -o $@
$(MP)/lm-storage.o: native/storage.c $(MP)/config
	$(METAL_CC) $(METAL_FLAGS) -ffp-contract=off -DMT_TRAIN_METAL -DMT_TRAIN_LM -MMD -MP -c $< -o $@
$(MP)/lm.o: native/lm.c $(MP)/config
	$(TOKENIZER_PKG) --exists icu-uc
	$(METAL_CC) $(METAL_FLAGS) $(shell $(TOKENIZER_PKG) --cflags icu-uc) -MMD -MP -c $< -o $@
$(MO)/train-lm: $(MP)/train-lm.o $(MP)/lm-storage.o $(MP)/lm.o $(TRAIN_COMMON)
	$(METAL_CC) $(METAL_FLAGS) $^ $(shell $(TOKENIZER_PKG) --libs icu-uc) -framework Foundation -framework Metal -lm -o $@
