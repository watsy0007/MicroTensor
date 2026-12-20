# T0: compiler and plan contracts; no model files required.
TEST_DIR := $(OBJ_ROOT)/tests
$(TEST_DIR)/config: config-force
	$(call config,$(shell cksum mk/tests.mk))
TEST_SRC := $(shell find tests -name '*.hs' -type f | sort)
$(CP)/GenerateM64.c: app/GenerateM64.hs $(HS_SRC) $(TEST_SRC) $(OBJ_ROOT)/mhs.config $(TEST_DIR)/config
	@mkdir -p $(@D)
	$(MHS) -isrc -iapp -itests GenerateM64 -o$@.tmp.c
	mv $@.tmp.c $@
$(CP)/TestM64.c: tests/TestM64.hs $(HS_SRC) $(TEST_SRC) $(OBJ_ROOT)/mhs.config $(TEST_DIR)/config
	@mkdir -p $(@D)
	$(MHS) -isrc -itests TestM64 -o$@.tmp.c
	mv $@.tmp.c $@
$(eval $(call cpu_app,GenerateM64,$(STORAGE_H),,$(TEST_DIR)/generate,$(STORAGE),))
$(TEST_DIR)/kernels.c: $(TEST_DIR)/generate
	$< > $@.tmp
	mv $@.tmp $@
$(TEST_DIR)/kernels.o: $(TEST_DIR)/kernels.c $(CP)/config
	$(CC) -O3 -ffp-contract=off -MMD -MP -c $< -o $@
$(eval $(call cpu_app,TestM64,$(STORAGE_H) native/generated_m61.h native/validate_m64.h,,$(TEST_DIR)/compiler,$(STORAGE) $(TEST_DIR)/kernels.o,))
-include $(wildcard $(TEST_DIR)/*.d)
.PHONY: test graph smoke smoke-cpu smoke-metal check-cpu check-metal
test graph: $(TEST_DIR)/compiler
	./$(TEST_DIR)/compiler +RTS -H20M -RTS
smoke: smoke-cpu
.PHONY: toolchain-smoke
toolchain-smoke:
	$(MAKE) -f mk/legacy.mk smoke
smoke-cpu: cpu
	$(PYTHON) tools/validate-runtime.py --backend cpu --suite smoke
smoke-metal: metal
	$(PYTHON) tools/validate-runtime.py --backend metal --suite smoke
check-cpu: cpu test
	$(PYTHON) tools/validate-runtime.py --backend cpu --suite full
check-metal: metal
	$(PYTHON) tools/validate-runtime.py --backend metal --suite full
