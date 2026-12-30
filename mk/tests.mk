# T0: compiler and plan contracts; no model files required.
TEST_DIR := $(OBJ_ROOT)/tests
TEST_ARGS ?=
$(TEST_DIR)/config: config-force
	$(call config,$(shell cksum mk/tests.mk))
TEST_SRC := $(shell find tests -name '*.hs' -type f | sort)
$(CP)/GenerateCompilerTestKernels.c: app/GenerateCompilerTestKernels.hs $(HS_SRC) $(TEST_SRC) $(OBJ_ROOT)/mhs.config $(TEST_DIR)/config
	@mkdir -p $(@D)
	$(MHS) -isrc -iapp -itests GenerateCompilerTestKernels -o$@.tmp.c
	mv $@.tmp.c $@
$(CP)/TestCompilerContracts.c: tests/TestCompilerContracts.hs $(HS_SRC) $(TEST_SRC) $(OBJ_ROOT)/mhs.config $(TEST_DIR)/config
	@mkdir -p $(@D)
	$(MHS) -isrc -itests TestCompilerContracts -o$@.tmp.c
	mv $@.tmp.c $@
$(eval $(call cpu_app,GenerateCompilerTestKernels,,,$(TEST_DIR)/generate,,))
$(TEST_DIR)/kernels.c: $(TEST_DIR)/generate
	$< > $@.tmp
	mv $@.tmp $@
$(TEST_DIR)/kernels.o: $(TEST_DIR)/kernels.c $(CP)/config
	$(CC) -O3 -ffp-contract=off -MMD -MP -c $< -o $@
$(eval $(call cpu_app,TestCompilerContracts,$(STORAGE_H) native/generated_elementwise.h native/compiler_validation.h,,$(TEST_DIR)/compiler,$(STORAGE) $(TEST_DIR)/kernels.o,))
-include $(wildcard $(TEST_DIR)/*.d)
.PHONY: test graph smoke smoke-cpu smoke-metal check-cpu check-metal
test graph: $(TEST_DIR)/compiler
	./$(TEST_DIR)/compiler +RTS -H20M -RTS $(TEST_ARGS)
smoke: smoke-cpu
smoke-cpu: cpu
	$(PYTHON) tools/validate-runtime.py --backend cpu --suite smoke
smoke-metal: metal
	$(PYTHON) tools/validate-runtime.py --backend metal --suite smoke
check-cpu: cpu test
	$(PYTHON) tools/validate-runtime.py --backend cpu --suite full
check-metal: metal
	$(PYTHON) tools/validate-runtime.py --backend metal --suite full

# Build once per source/configuration change. Always rerun the checks.
define reference_test
build/$(1): $(HS_SRC) $(TEST_SRC) $(OBJ_ROOT)/mhs.config $(TEST_DIR)/config
	@mkdir -p $$(@D)
	$$(MHS) -isrc -itests $(2) -o$$@
endef

$(eval $(call reference_test,bench-graph,BenchGraph))
.PHONY: bench-graph
bench-graph: build/bench-graph
	$(PYTHON) tools/bench-graph.py

$(eval $(call reference_test,test-ad,TestAutodiff))
.PHONY: test-ad
test-ad: build/test-ad
	./build/test-ad

$(eval $(call reference_test,bench-expr,BenchExpr))
.PHONY: bench-expr
bench-expr: build/bench-expr
	$(PYTHON) tools/bench-expr.py

$(eval $(call reference_test,validate-m10,ValidateM10))
.PHONY: validate-m10
validate-m10: build/validate-m10
	$(PYTHON) tools/validate-m10.py

.PHONY: validate-c31 bench-c31
$(eval $(call reference_test,validate-c31,ValidateC31))

validate-c31 bench-c31: build/validate-c31
	./build/validate-c31 guards
	$(PYTHON) tools/validate-c31.py $(if $(filter bench-c31,$@),--large)

$(eval $(call reference_test,test-cpu-stack,TestCPUStack))
.PHONY: test-cpu-stack
test-cpu-stack: build/test-cpu-stack
	ulimit -s 2048 && ./build/test-cpu-stack

$(eval $(call reference_test,bench-tensor,BenchTensor))
.PHONY: bench-tensor
bench-tensor: build/bench-tensor
	$(PYTHON) tools/bench-tensor.py

# Keep benchmarks serial even if an outer make enables parallel jobs.
.PHONY: validate-c33
validate-c33:
	$(MAKE) -j1 test-ad graph test-cpu-stack validate-m10 validate-c31 bench-expr bench-tensor bench-c31

$(eval $(call reference_test,bench-cpu-views,BenchCPUViews))
.PHONY: bench-cpu-views
bench-cpu-views: build/bench-cpu-views
	./build/bench-cpu-views

$(eval $(call reference_test,bench-cpu-memory,BenchCPUMemory))
.PHONY: bench-cpu-memory
bench-cpu-memory: build/bench-cpu-memory
	./build/bench-cpu-memory

$(eval $(call reference_test,bench-cpu-arena,BenchCPUArena))
.PHONY: bench-cpu-arena
bench-cpu-arena: build/bench-cpu-arena
	./build/bench-cpu-arena

$(CP)/TestNativeCompile.c: tests/TestNativeCompile.hs $(HS_SRC) $(TEST_SRC) $(OBJ_ROOT)/mhs.config $(TEST_DIR)/config
	@mkdir -p $(@D)
	$(MHS) -isrc -itests TestNativeCompile -o$@.tmp.c
	mv $@.tmp.c $@
$(eval $(call cpu_app,TestNativeCompile,$(STORAGE_H),,$(TEST_DIR)/native-compile,$(STORAGE),))
.PHONY: test-native-compile
test-native-compile: $(TEST_DIR)/native-compile
	./$<

# Use a separate table so a missing Expr kernel cannot match a graph fixture.
$(TEST_DIR)/expr.c: $(TEST_DIR)/generate
	$< expr-c > $@.tmp
	mv $@.tmp $@
$(TEST_DIR)/expr.metal: $(TEST_DIR)/generate
	$< expr-metal > $@.tmp
	mv $@.tmp $@
$(TEST_DIR)/expr.o: $(TEST_DIR)/expr.c $(CP)/config
	$(CC) -O3 -ffp-contract=off -MMD -MP -c $< -o $@
$(CP)/TestAOT.c: tests/TestAOT.hs $(HS_SRC) $(TEST_SRC) $(OBJ_ROOT)/mhs.config $(TEST_DIR)/config
	@mkdir -p $(@D)
	$(MHS) -isrc -itests TestAOT -o$@.tmp.c
	mv $@.tmp.c $@
$(eval $(call cpu_app,TestAOT,$(STORAGE_H) native/generated_elementwise.h,,$(TEST_DIR)/test-aot,$(STORAGE) $(TEST_DIR)/expr.o,))
.PHONY: test-aot
test-aot: $(TEST_DIR)/test-aot $(TEST_DIR)/expr.metal $(TEST_DIR)/expr-launches.h
	./$<

$(TEST_DIR)/expr-launches.h: $(TEST_DIR)/generate
	$< expr-manifest > $@.tmp
	mv $@.tmp $@

# Consume the Docker artifacts without rebuilding MicroHs targets on the host.
.PHONY: test-aot-metal
test-aot-metal:
	@for f in expr.c expr.metal expr-launches.h; do test -s "$(TEST_DIR)/$$f" || { echo 'Run make test-aot in Docker first'; exit 1; }; done
	xcrun --sdk macosx metal -fno-fast-math -c $(TEST_DIR)/expr.metal -o $(TEST_DIR)/expr.air
	xcrun --sdk macosx metallib $(TEST_DIR)/expr.air -o $(TEST_DIR)/expr.metallib
	$(METAL_CC) -O2 -ffp-contract=off -c $(TEST_DIR)/expr.c -o $(TEST_DIR)/expr-host.o
	$(METAL_CC) -O2 -fobjc-arc -I$(TEST_DIR) -Inative tools/test-aot-metal.m $(TEST_DIR)/expr-host.o -framework Foundation -framework Metal -o $(TEST_DIR)/test-aot-metal
	./$(TEST_DIR)/test-aot-metal $(TEST_DIR)/expr.metallib

# M11.2: plan real mapped weights without linking CPU or Metal kernels.
$(CP)/TestWeights.c: tests/TestWeights.hs $(HS_SRC) $(OBJ_ROOT)/mhs.config $(TEST_DIR)/config
	@mkdir -p $(@D)
	$(MHS) -isrc -itests TestWeights -o$@.tmp.c
	mv $@.tmp.c $@
$(eval $(call cpu_app,TestWeights,native/gguf_map.h native/gguf_scan.h,,$(TEST_DIR)/weights,$(CP)/gguf_map.o $(CP)/gguf_scan.o,))
.PHONY: test-weights
test-weights: $(TEST_DIR)/weights
	$(PYTHON) tools/smoke-gguf-plan.py --weights-only

$(CP)/TestLinear.c: tests/TestLinear.hs $(HS_SRC) $(OBJ_ROOT)/mhs.config $(TEST_DIR)/config
	@mkdir -p $(@D)
	$(MHS) -isrc -itests TestLinear -o$@.tmp.c
	mv $@.tmp.c $@
$(eval $(call cpu_app,TestLinear,$(CPU_HEADERS),$(GEN)/kernel_table.h,$(TEST_DIR)/linear,$(CPU_OBJS) $(CP)/generated.o,))
.PHONY: test-linear
test-linear: $(TEST_DIR)/linear build/validate-runtime
	$(PYTHON) tools/smoke-gguf-plan.py --compiled

.PHONY: test-ffn
test-ffn: graph build/validate-runtime
	$(PYTHON) tools/validate-ffn.py

.PHONY: test-attention-kv
test-attention-kv: graph build/validate-runtime
	$(PYTHON) tools/validate-attention.py

.PHONY: test-transformer
test-transformer: graph build/validate-runtime
	$(PYTHON) tools/validate-transformer.py

$(CP)/TestTraining.c: tests/TestTraining.hs $(HS_SRC) $(TEST_SRC) $(OBJ_ROOT)/mhs.config $(TEST_DIR)/config
	@mkdir -p $(@D)
	$(MHS) -isrc -itests TestTraining -o$@.tmp.c
	mv $@.tmp.c $@
$(eval $(call cpu_app,TestTraining,$(STORAGE_H) native/training_io.h,,$(TEST_DIR)/training,$(STORAGE) $(CP)/training_io.o,))
.PHONY: test-training
$(TEST_DIR)/test-storage: native/test-storage.c native/training_matmul.h native/test-training-matmul.h native/training_ops.h native/test-training-ops.h native/metal_training.h native/training_silu_index.h $(STORAGE_H) $(STORAGE)
	@mkdir -p $(@D)
	$(CC) $(KERNEL_FLAGS) $< $(STORAGE) -lm -o $@
test-training: $(TEST_DIR)/training $(TEST_DIR)/test-storage
	./$(TEST_DIR)/test-storage
	MT_TRAIN_ARENA=0 ./$<
	MT_TRAIN_ARENA=1 ./$<
