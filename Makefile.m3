include Makefile.m2

.DEFAULT_GOAL := test-m3

# ============================================================
# Native object and header groups
# ============================================================

M30_RSS := build/m30-rss.o

M30_OBJS := \
	$(M2_PROFILE_OBJECTS) \
	$(M30_RSS)

M30_HEADERS := \
	$(M2_PROFILE_HEADERS) \
	native/rss_m30.h

M3_TEST_TIMEOUT ?= 60

.PHONY: \
	test-m3 \
	runtime-stages \
	test-lifecycle-m3

# ============================================================
# M3 full regression
# ============================================================

test-m3: test-lifecycle-m3

# ============================================================
# Native RSS measurement
# ============================================================

build/m30-rss.o: native/rss_m30.c native/rss_m30.h
	mkdir -p $(@D)
	$(CC) -std=c99 -O3 -Wall -Wextra -Werror -c $< -o $@

# ============================================================
# M3.0: Runtime stages
# ============================================================

runtime-stages: $(M30_OBJS)
	$(call mhs-build,RuntimeStages,build/runtime-stages,-iapp,$(M30_HEADERS),$(M30_OBJS))

# ============================================================
# M3: Runtime lifecycle correctness
# ============================================================

.PHONY: fixture-m31
fixture-m31:
	$(PYTHON) tools/fixture-m25.py

test-lifecycle-m3: $(M24_OBJECTS) fixture-m31
	$(call mhs-build,TestLifecycleM3,build/test-lifecycle-m3,-itests,$(M24_HEADERS),$(M24_OBJECTS))
	timeout $(M3_TEST_TIMEOUT) ./build/test-lifecycle-m3


# M3.1: persistent plans and runtime bindings
.PHONY: test-plan-m31 benchmark-m31

test-m3: test-plan-m31

test-plan-m31: $(M24_OBJECTS) fixture-m31
	$(call mhs-build,TestPlanM31,build/test-plan-m31,-itests,$(M24_HEADERS),$(M24_OBJECTS))
	timeout $(M3_TEST_TIMEOUT) ./build/test-plan-m31

benchmark-m31: $(M2_PROFILE_OBJECTS)
	$(call mhs-build,BenchmarkM31,build/benchmark-m31,-iapp,$(M2_PROFILE_HEADERS),$(M2_PROFILE_OBJECTS))

.PHONY: test-session-m32 benchmark-m32
test-m3: test-session-m32
test-session-m32: $(M24_OBJECTS) fixture-m31
	$(call mhs-build,TestSessionM32,build/test-session-m32,-itests,$(M24_HEADERS),$(M24_OBJECTS))
	timeout $(M3_TEST_TIMEOUT) ./build/test-session-m32
benchmark-m32: $(M2_PROFILE_OBJECTS)
	$(call mhs-build,BenchmarkM32,build/benchmark-m32,-iapp,$(M2_PROFILE_HEADERS),$(M2_PROFILE_OBJECTS))

.PHONY: test-dynamic-m33 benchmark-m33
test-m3: test-dynamic-m33
test-dynamic-m33: $(M24_OBJECTS) fixture-m31
	$(call mhs-build,TestDynamicM33,build/test-dynamic-m33,-itests,$(M24_HEADERS),$(M24_OBJECTS))
	timeout $(M3_TEST_TIMEOUT) ./build/test-dynamic-m33
benchmark-m33: $(M2_PROFILE_OBJECTS)
	$(call mhs-build,BenchmarkM33,build/benchmark-m33,-iapp,$(M2_PROFILE_HEADERS),$(M2_PROFILE_OBJECTS))

.PHONY: test-multi-m34 benchmark-m34
test-m3: test-multi-m34
test-multi-m34: $(M24_OBJECTS) fixture-m31
	$(call mhs-build,TestMultiM34,build/test-multi-m34,-itests,$(M24_HEADERS),$(M24_OBJECTS))
	timeout $(M3_TEST_TIMEOUT) ./build/test-multi-m34
benchmark-m34: $(M2_PROFILE_OBJECTS)
	$(call mhs-build,BenchmarkM34,build/benchmark-m34,-iapp,$(M2_PROFILE_HEADERS),$(M2_PROFILE_OBJECTS))

.PHONY: test-sampling-m35 benchmark-m35
test-m3: test-sampling-m35
test-sampling-m35: $(M24_OBJECTS) fixture-m31
	$(call mhs-build,TestSamplingM35,build/test-sampling-m35,-itests,$(M24_HEADERS),$(M24_OBJECTS))
	timeout $(M3_TEST_TIMEOUT) ./build/test-sampling-m35
benchmark-m35: $(M2_PROFILE_OBJECTS)
	$(call mhs-build,BenchmarkM35,build/benchmark-m35,-iapp,$(M2_PROFILE_HEADERS),$(M2_PROFILE_OBJECTS))

.PHONY: test-prefill-m361 benchmark-m361
test-m3: test-prefill-m361
test-prefill-m361: $(M24_OBJECTS) fixture-m31
	$(call mhs-build,TestPrefillM361,build/test-prefill-m361,-itests,$(M24_HEADERS),$(M24_OBJECTS))
	timeout $(M3_TEST_TIMEOUT) ./build/test-prefill-m361
benchmark-m361: $(M2_PROFILE_OBJECTS)
	$(call mhs-build,BenchmarkM361,build/benchmark-m361,-iapp,$(M2_PROFILE_HEADERS),$(M2_PROFILE_OBJECTS))

.PHONY: test-batch-m362 benchmark-m362
test-m3: test-batch-m362
test-batch-m362: $(M24_OBJECTS) fixture-m31
	$(call mhs-build,TestBatchM362,build/test-batch-m362,-itests,$(M24_HEADERS),$(M24_OBJECTS))
	timeout $(M3_TEST_TIMEOUT) ./build/test-batch-m362
benchmark-m362: $(M2_PROFILE_OBJECTS)
	$(call mhs-build,BenchmarkM362,build/benchmark-m362,-iapp,$(M2_PROFILE_HEADERS),$(M2_PROFILE_OBJECTS))

.PHONY: test-rope-m363 benchmark-m363
test-m3: test-rope-m363
test-rope-m363: $(M24_OBJECTS) fixture-m31
	$(call mhs-build,TestRopeM363,build/test-rope-m363,-itests,$(M24_HEADERS),$(M24_OBJECTS))
	timeout $(M3_TEST_TIMEOUT) ./build/test-rope-m363
benchmark-m363: $(M2_PROFILE_OBJECTS)
	$(call mhs-build,BenchmarkM363,build/benchmark-m363,-iapp,$(M2_PROFILE_HEADERS),$(M2_PROFILE_OBJECTS))

.PHONY: test-kv-m364 benchmark-m364
test-m3: test-kv-m364
test-kv-m364: $(M24_OBJECTS)
	$(call mhs-build,TestKVM364,build/test-kv-m364,-itests,$(M24_HEADERS),$(M24_OBJECTS))
	timeout $(M3_TEST_TIMEOUT) ./build/test-kv-m364
benchmark-m364: $(M2_PROFILE_OBJECTS)
	$(call mhs-build,BenchmarkM364,build/benchmark-m364,-iapp,$(M2_PROFILE_HEADERS),$(M2_PROFILE_OBJECTS))

.PHONY: test-attention-m365 benchmark-m365
test-m3: test-attention-m365
test-attention-m365: $(M24_OBJECTS)
	$(call mhs-build,TestAttentionM365,build/test-attention-m365,-itests,$(M24_HEADERS),$(M24_OBJECTS))
	timeout $(M3_TEST_TIMEOUT) ./build/test-attention-m365
benchmark-m365: $(M2_PROFILE_OBJECTS)
	$(call mhs-build,BenchmarkM365,build/benchmark-m365,-iapp,$(M2_PROFILE_HEADERS),$(M2_PROFILE_OBJECTS))

.PHONY: test-chunk-m366 benchmark-m366
test-m3: test-chunk-m366
test-chunk-m366: $(M24_OBJECTS) fixture-m31
	$(call mhs-build,TestChunkM366,build/test-chunk-m366,-itests,$(M24_HEADERS),$(M24_OBJECTS))
	timeout $(M3_TEST_TIMEOUT) ./build/test-chunk-m366
benchmark-m366: $(M2_PROFILE_OBJECTS)
	$(call mhs-build,BenchmarkM366,build/benchmark-m366,-iapp,$(M2_PROFILE_HEADERS),$(M2_PROFILE_OBJECTS))

.PHONY: benchmark-m367
benchmark-m367: $(M2_PROFILE_OBJECTS)
	$(call mhs-build,BenchmarkM367,build/benchmark-m367,-iapp,$(M2_PROFILE_HEADERS),$(M2_PROFILE_OBJECTS))
