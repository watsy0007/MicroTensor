# Rules from Makefile.m1
include mk/microhs.mk

KERNEL_FLAGS ?= -std=c99 -O3 -ffp-contract=off
NATIVE_TEST_FLAGS = $(KERNEL_FLAGS) -Wall -Wextra -Werror

# Native object groups.

KERNEL_OBJS := build/kernels.o

SESSION_OBJS := \
	build/session.o \
	$(KERNEL_OBJS)

STORAGE_OBJS := \
	build/storage.o \
	$(SESSION_OBJS)

# Native header groups.

KERNEL_HEADERS := native/kernels.h

SESSION_HEADERS := \
	native/session.h \
	$(KERNEL_HEADERS)

STORAGE_HEADERS := \
	native/storage.h \
	$(SESSION_HEADERS)

VALIDATION_OBJ := build/validation.o
VALIDATION_HDR := native/validation.h

.PHONY: \
	test-m1 \
	test-m10 test-m11 test-m12 test-m13 test-m14 \
	test-native11 test-native12 test-native13 test-native14 \
	bench-session-m13 bench-storage-m13

# ============================================================
# M1 full regression
# ============================================================

test-m1: \
	test-m10 \
	test-native11 test-m11 \
	test-native12 test-m12 \
	test-native13 test-m13 \
	test-native14 test-m14

# ============================================================
# M1.0: Pure Haskell
# ============================================================

test-m10:
	mkdir -p build
	$(MHS) -isrc -itests TestM1 -obuild/test-m1
	./build/test-m1

# ============================================================
# Native correctness tests
# ============================================================

test-native11:
	mkdir -p build
	$(CC) $(NATIVE_TEST_FLAGS) \
		native/kernels.c \
		native/test.c \
		-lm -o build/test-native11
	./build/test-native11

test-native12:
	mkdir -p build
	$(CC) $(NATIVE_TEST_FLAGS) \
		native/session.c \
		native/test-session.c \
		-lm -o build/test-native12
	./build/test-native12

test-native13:
	mkdir -p build
	$(CC) $(NATIVE_TEST_FLAGS) \
		native/storage.c \
		native/session.c \
		native/test-storage.c \
		-lm -o build/test-native13
	./build/test-native13

test-native14: test-native13

# ============================================================
# Native objects
# ============================================================

build/session.o: native/session.c native/session.h
	mkdir -p $(@D)
	$(CC) $(KERNEL_FLAGS) -c $< -o $@

build/storage.o: native/storage.c native/storage.h native/session.h
	mkdir -p $(@D)
	$(CC) $(KERNEL_FLAGS) -c $< -o $@

build/kernels.o: native/kernels.c native/kernels.h
	mkdir -p $(@D)
	$(CC) $(KERNEL_FLAGS) -c $< -o $@

$(VALIDATION_OBJ): native/validation.c $(VALIDATION_HDR)
	mkdir -p build
	$(CC) -std=c11 -O3 -Wall -Wextra -Werror \
		-fno-fast-math -c $< -o $@

# ============================================================
# M1.1: Native kernels
# ============================================================

test-m11: $(KERNEL_OBJS)
	$(call mhs-build,TestFastM1,build/test-m11,-itests,$(KERNEL_HEADERS),$(KERNEL_OBJS))
	./build/test-m11

# ============================================================
# M1.2: Session
# ============================================================

test-m12: $(SESSION_OBJS)
	$(call mhs-build,TestSessionM1,build/test-m12,-itests,$(SESSION_HEADERS),$(SESSION_OBJS))
	./build/test-m12

# ============================================================
# M1.3: Storage
# ============================================================

test-m13: $(STORAGE_OBJS)
	$(call mhs-build,TestStorageM1,build/test-m13,-itests,$(STORAGE_HEADERS),$(STORAGE_OBJS))
	./build/test-m13

# ============================================================
# M1.4: Hardening
# ============================================================

test-m14: $(STORAGE_OBJS)
	$(call mhs-build,TestHardeningM1,build/test-m14,-itests,$(STORAGE_HEADERS),$(STORAGE_OBJS))
	./build/test-m14

# ============================================================
# Benchmarks
# ============================================================

bench-session-m13: $(STORAGE_OBJS)
	$(call mhs-build,BenchSessionM1,build/bench-session-m13,-ibenches,$(STORAGE_HEADERS),$(STORAGE_OBJS))
	./build/bench-session-m13

bench-storage-m13: $(STORAGE_OBJS)
	$(call mhs-build,BenchStorageM1,build/bench-storage-m13,-ibenches,$(STORAGE_HEADERS),$(STORAGE_OBJS))
	./build/bench-storage-m13

# Rules from Makefile.m2
PYTHON ?= python3
LLAMA2_DIR ?= vendor/llama2.c

# ============================================================
# Native object groups
# ============================================================

M2_BYTE := build/byte_output.o
M2_PROFILE := build/profile.o
M2_DETAIL_PROFILE := build/detail_profile.o

M24_OBJECTS := \
	$(STORAGE_OBJS) \
	build/checkpoint.o \
	$(M2_BYTE)

M24_HEADERS := \
	$(STORAGE_HEADERS) \
	native/checkpoint.h \
	native/byte_output.h

M2_PROFILE_OBJECTS := \
	$(M24_OBJECTS) \
	$(M2_PROFILE)

M2_PROFILE_HEADERS := \
	$(M24_HEADERS) \
	native/profile.h

M2_DETAIL_OBJECTS := \
	$(M2_PROFILE_OBJECTS) \
	$(M2_DETAIL_PROFILE)

M2_DETAIL_HEADERS := \
	$(M2_PROFILE_HEADERS) \
	native/detail_profile.h

# ============================================================
# Targets
# ============================================================

.PHONY: \
	test-m2 \
	test-m21 test-m22 test-m23 \
	test-m24 test-m25 test-m26 \
	inspect-model inspect-cache \
	generate generate-utf8 \
	dump-logits test-utf8 \
	benchmark-m2 benchmark-detail \
	test-profile-kv benchmark-forward \
	ref-benchmark baseline-runtime

# ============================================================
# M2 full regression
# ============================================================

test-m2: \
	test-m21 \
	test-m22 \
	test-m23 \
	test-m24 \
	test-m25 \
	test-m26 \
	test-utf8 \
	test-profile-kv

# ============================================================
# Native objects
# ============================================================

build/checkpoint.o: native/checkpoint.c native/checkpoint.h
	mkdir -p $(@D)
	$(CC) -std=c99 -O3 -Wall -Wextra -Werror -c $< -o $@

build/byte_output.o: native/byte_output.c native/byte_output.h
	mkdir -p $(@D)
	$(CC) -O3 -c $< -o $@

build/profile.o: native/profile.c native/profile.h
	mkdir -p $(@D)
	$(CC) -std=c99 -O3 -Wall -Wextra -Werror -c $< -o $@

build/detail_profile.o: native/detail_profile.c native/detail_profile.h
	mkdir -p $(@D)
	$(CC) -std=c99 -O3 -Wall -Wextra -Werror -c $< -o $@

# ============================================================
# M2.1: Neural network primitives
# ============================================================

test-m21: $(STORAGE_OBJS)
	$(call mhs-build,TestNNM2,build/test-m21,-itests,$(STORAGE_HEADERS),$(STORAGE_OBJS))
	./build/test-m21

# ============================================================
# M2.2: Attention
# ============================================================

test-m22: $(STORAGE_OBJS)
	$(call mhs-build,TestAttentionM2,build/test-m22,-itests,$(STORAGE_HEADERS),$(STORAGE_OBJS))
	./build/test-m22

# ============================================================
# M2.3: Llama model
# ============================================================

test-m23: $(STORAGE_OBJS)
	$(call mhs-build,TestLlamaM2,build/test-m23,-itests,$(STORAGE_HEADERS),$(STORAGE_OBJS))
	./build/test-m23

# ============================================================
# M2.4: Checkpoint loading
# ============================================================

test-m24: $(M24_OBJECTS)
	$(PYTHON) tools/fixture-m24.py
	$(call mhs-build,TestCheckpointM2,build/test-m24,-itests,$(M24_HEADERS),$(M24_OBJECTS))
	./build/test-m24

inspect-model: $(M24_OBJECTS)
	$(call mhs-build,InspectModel,build/inspect-model,-iapp,$(M24_HEADERS),$(M24_OBJECTS))

# ============================================================
# M2.5: KV Cache
# ============================================================

test-m25: $(M24_OBJECTS)
	$(PYTHON) tools/fixture-m25.py
	$(call mhs-build,TestKVM2,build/test-m25,-itests,$(M24_HEADERS),$(M24_OBJECTS))
	./build/test-m25

inspect-cache: $(M24_OBJECTS)
	$(call mhs-build,InspectCache,build/inspect-cache,-iapp,$(M24_HEADERS),$(M24_OBJECTS))

# ============================================================
# M2.6: Generation
# ============================================================

test-m26:
	mkdir -p build
	$(PYTHON) tools/fixture-m26.py
	$(call mhs-build,TestGenerationM2,build/test-m26,-itests,,)
	./build/test-m26

GENERATE_MODULE ?= GenerateReference
GENERATE_HEADERS ?=
GENERATE_OBJECTS ?=
generate: $(M24_OBJECTS)
	$(call mhs-build,$(GENERATE_MODULE),build/generate,-iapp,$(M24_HEADERS) $(GENERATE_HEADERS),$(M24_OBJECTS) $(GENERATE_OBJECTS))

# ============================================================
# Logits inspection
# ============================================================

dump-logits: $(M24_OBJECTS)
	$(call mhs-build,DumpLogits,build/dump-logits,-iapp,$(M24_HEADERS),$(M24_OBJECTS))

# ============================================================
# UTF-8 output
# ============================================================

generate-utf8: generate

test-utf8: $(M2_BYTE)
	$(call mhs-build,TestUTF8,build/test-utf8,-iapp,native/byte_output.h,$(M2_BYTE))
	./build/test-utf8 > build/utf8.bin
	$(PYTHON) -c 'from pathlib import Path; assert Path("build/utf8.bin").read_bytes() == bytes.fromhex("e4 bd a0 f0 9f 98 80"); print("UTF-8 OK")'

# ============================================================
# Benchmark
# ============================================================

benchmark-m2: $(M2_PROFILE_OBJECTS)
	$(call mhs-build,BenchmarkM2,build/benchmark-m2,-iapp,$(M2_PROFILE_HEADERS),$(M2_PROFILE_OBJECTS))

# ============================================================
# Detailed profiling
# ============================================================

benchmark-detail: $(M2_DETAIL_OBJECTS)
	$(PYTHON) tools/prepare-profile.py
	$(call mhs-build,BenchmarkDetail,build/benchmark-detail,-iapp,$(M2_DETAIL_HEADERS),$(M2_DETAIL_OBJECTS),build/profile-src)

test-profile-kv: benchmark-detail test-m25
	$(call mhs-build,TestKVM2,build/test-profile-kv,-itests,$(M2_DETAIL_HEADERS),$(M2_DETAIL_OBJECTS),build/profile-src)
	./build/test-profile-kv

# ============================================================
# Forward benchmark
# ============================================================

benchmark-forward: $(M2_PROFILE_OBJECTS)
	$(call mhs-build,BenchmarkForward,build/benchmark-forward,-iapp,$(M2_PROFILE_HEADERS),$(M2_PROFILE_OBJECTS))

# ============================================================
# Reference implementation
# ============================================================

ref-benchmark: $(M2_PROFILE)
	$(CC) -O3 -I"$(LLAMA2_DIR)" -Inative \
		tools/ref-benchmark.c \
		$(M2_PROFILE) \
		-lm -o build/ref-benchmark

# ============================================================
# Runtime baseline
# ============================================================

baseline-runtime: $(M2_PROFILE)
	$(call mhs-build,BaselineRuntime,build/baseline-runtime,-iapp,native/profile.h,$(M2_PROFILE))

# Rules from Makefile.m3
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

# Rules from Makefile.m4
TOK_OBJ := build/tokenizer_compact.o build/bpe_incremental.o
TOK_HDR := native/tokenizer_compact.h native/bpe_incremental.h
GENERATE_MODULE := Generate
GENERATE_HEADERS = $(TOK_HDR)
GENERATE_OBJECTS = $(TOK_OBJ)
.PHONY: tokenizer-profile test-m4
tokenizer-profile: $(M30_OBJS) $(TOK_OBJ)
	$(call mhs-build,TokenizerProfile,build/tokenizer-profile,-iapp,$(M30_HEADERS) $(TOK_HDR),$(M30_OBJS) $(TOK_OBJ))
test-m4: test-compact test-bpe-native
.PHONY: test-all-m4 test-bpe-native generate-reference
test-all-m4: test-m1 test-m2 test-m3 test-m4

# M4.0 Compact vocabulary
.PHONY: tokenizer-profile-compact generate-compact test-compact
build/tokenizer_compact.o: native/tokenizer_compact.c $(TOK_HDR)
	mkdir -p build
	$(CC) -std=c11 -O3 -Wall -Wextra -Werror -c $< -o $@
build/bpe_incremental.o: native/bpe_incremental.c $(TOK_HDR)
	mkdir -p build
	$(CC) -std=c11 -O3 -Wall -Wextra -Werror -c $< -o $@
generate: $(TOK_OBJ)
generate-reference: $(M24_OBJECTS)
	$(call mhs-build,GenerateReference,build/generate-reference,-iapp,$(M24_HEADERS),$(M24_OBJECTS))
# Compatibility aliases: same executable, no duplicate Haskell application.
tokenizer-profile-compact: tokenizer-profile
	cp build/tokenizer-profile build/tokenizer-profile-compact
generate-compact: generate
	cp build/generate build/generate-compact
build/libbpe-test.so: native/tokenizer_compact.c native/bpe_incremental.c $(TOK_HDR)
	mkdir -p build
	$(CC) -std=c11 -O3 -Wall -Wextra -Werror -shared -fPIC native/tokenizer_compact.c native/bpe_incremental.c -o $@
test-bpe-native: build/libbpe-test.so
	$(PYTHON) tools/test-bpe-native.py $<
test-compact: test-m26 $(TOK_OBJ)
	$(call mhs-build,TestCompactTokenizer,build/test-compact,-itests,$(TOK_HDR),$(TOK_OBJ))
	./build/test-compact

GGUF_OBJ := build/gguf_scan.o
GGUF_HDR := native/gguf_scan.h
$(GGUF_OBJ): native/gguf_scan.c $(GGUF_HDR)
	mkdir -p build
	$(CC) -std=c11 -O3 -Wall -Wextra -Werror -c $< -o $@

# M4.1.1 GGUF header and bounded binary reader
.PHONY: inspect-gguf test-m411 gguf-fixtures
inspect-gguf: $(GGUF_OBJ)
	mkdir -p build
	$(call mhs-build,InspectGGUF,build/inspect-gguf,-iapp,$(GGUF_HDR),$(GGUF_OBJ))
gguf-fixtures:
	$(PYTHON) tools/generate-gguf-fixtures.py
test-m411: gguf-fixtures $(GGUF_OBJ)
	$(call mhs-build,TestGGUFHeader,build/test-m411,-itests,$(GGUF_HDR),$(GGUF_OBJ))
	./build/test-m411
test-m4: test-m411

# M4.1.2 typed metadata scanner
.PHONY: test-m412
test-m412: gguf-fixtures $(GGUF_OBJ)
	$(call mhs-build,TestGGUFMetadata,build/test-m412,-itests,$(GGUF_HDR),$(GGUF_OBJ))
	./build/test-m412
test-m4: test-m412

.PHONY: test-m4121
test-m4121: gguf-fixtures $(GGUF_OBJ)
	$(call mhs-build,TestGGUFReader,build/test-m4121,-itests,$(GGUF_HDR),$(GGUF_OBJ))
	./build/test-m4121
test-m4: test-m4121

.PHONY: test-m4121c
test-m4121c: gguf-fixtures $(GGUF_OBJ)
	$(call mhs-build,TestGGUFNative,build/test-m4121c,-itests,$(GGUF_HDR),$(GGUF_OBJ))
	./build/test-m4121c
test-m4: test-m4121c

.PHONY: test-m413
test-m413: gguf-fixtures $(GGUF_OBJ)
	$(call mhs-build,TestGGUFTensor,build/test-m413,-itests,$(GGUF_HDR),$(GGUF_OBJ))
	./build/test-m413
test-m4: test-m413

.PHONY: test-m414
test-m414: gguf-fixtures $(GGUF_OBJ)
	$(call mhs-build,TestGGUFLayout,build/test-m414,-itests,$(GGUF_HDR),$(GGUF_OBJ))
	./build/test-m414
test-m4: test-m414

.PHONY: test-m415
test-m415: gguf-fixtures $(GGUF_OBJ)
	$(call mhs-build,TestGGUFModel,build/test-m415,-itests,$(GGUF_HDR),$(GGUF_OBJ))
	./build/test-m415
test-m4: test-m415

# M4.1.6 scoped POSIX mapping
MAP_OBJ := build/gguf_map.o
MAP_HDR := native/gguf_map.h
$(MAP_OBJ): native/gguf_map.c $(MAP_HDR)
	mkdir -p build
	$(CC) -std=c11 -O3 -Wall -Wextra -Werror -c $< -o $@
.PHONY: inspect-mapped test-m416
inspect-mapped: $(GGUF_OBJ) $(MAP_OBJ)
	$(call mhs-build,InspectMapped,build/inspect-mapped,-iapp,$(GGUF_HDR) $(MAP_HDR),$(GGUF_OBJ) $(MAP_OBJ))
test-m416: gguf-fixtures $(GGUF_OBJ) $(MAP_OBJ)
	$(call mhs-build,TestGGUFMapped,build/test-m416,-itests,$(GGUF_HDR) $(MAP_HDR),$(GGUF_OBJ) $(MAP_OBJ))
	./build/test-m416
test-m4: test-m416

# M4.2.1 scalar Q8_0 codec
Q8_OBJ := build/quant_q8.o
Q8_HDR := native/quant_q8.h
$(Q8_OBJ): native/quant_q8.c $(Q8_HDR)
	mkdir -p build
	$(CC) -std=c11 -O3 -Wall -Wextra -Werror -c $< -o $@
build/libq8-test.so: native/quant_q8.c $(Q8_HDR)
	mkdir -p build
	$(CC) -std=c11 -O3 -Wall -Wextra -Werror -shared -fPIC $< -lm -o $@
.PHONY: test-q8-native test-m421
test-q8-native: build/libq8-test.so
	$(PYTHON) tests/test-q8-native.py $<
test-m421: gguf-fixtures test-q8-native $(GGUF_OBJ) $(MAP_OBJ) $(Q8_OBJ)
	$(call mhs-build,TestGGUFQuant,build/test-m421,-itests,$(GGUF_HDR) $(MAP_HDR) $(Q8_HDR),$(GGUF_OBJ) $(MAP_OBJ) $(Q8_OBJ))
	./build/test-m421
test-m4: test-m421

# M4.2.2 zero-copy storage views
.PHONY: test-m422
test-m422: gguf-fixtures $(GGUF_OBJ) $(MAP_OBJ) $(Q8_OBJ)
	$(call mhs-build,TestGGUFStorage,build/test-m422,-itests,$(GGUF_HDR) $(MAP_HDR) $(Q8_HDR),$(GGUF_OBJ) $(MAP_OBJ) $(Q8_OBJ))
	./build/test-m422
test-m4: test-m422

# M4.2.3 reusable output workspace and mixed storage reads
.PHONY: test-m423 test-f32-native
test-f32-native: build/libq8-test.so
	$(PYTHON) tests/test-f32-native.py $<
test-m423: gguf-fixtures test-f32-native $(GGUF_OBJ) $(MAP_OBJ) $(Q8_OBJ)
	$(call mhs-build,TestGGUFOperations,build/test-m423,-itests,$(GGUF_HDR) $(MAP_HDR) $(Q8_HDR),$(GGUF_OBJ) $(MAP_OBJ) $(Q8_OBJ))
	./build/test-m423
test-m4: test-m423

# M4.2.4 fused scalar matvec
.PHONY: test-matvec-native test-m424
test-matvec-native: build/libq8-test.so
	$(PYTHON) tests/test-matvec-native.py $<
test-m424: gguf-fixtures test-matvec-native $(GGUF_OBJ) $(MAP_OBJ) $(Q8_OBJ)
	$(call mhs-build,TestGGUFMatVec,build/test-m424,-itests,$(GGUF_HDR) $(MAP_HDR) $(Q8_HDR),$(GGUF_OBJ) $(MAP_OBJ) $(Q8_OBJ))
	./build/test-m424
test-m4: test-m424

# M4.2.5 compile-time ARM64 NEON dispatch
.PHONY: test-neon-native test-m425 benchmark-m425
test-neon-native: build/libq8-test.so
	$(PYTHON) tests/test-neon-native.py $<
test-m425: test-neon-native test-m424
test-m4: test-m425
benchmark-m425: build/libq8-test.so
	$(PYTHON) tools/benchmark-matvec.py $<

# M4.2.5.1 experimental scale backends (production dispatch unchanged)
.PHONY: test-m4251 benchmark-m4251
test-m4251: build/libq8-test.so
	$(PYTHON) tools/benchmark-scale.py $< --test --width 64 --rows 17
benchmark-m4251: build/libq8-test.so
	$(PYTHON) tools/benchmark-scale.py $<
test-m4: test-m4251

# M4.2.5.2 production bitwise and experimental SIMD kernels
.PHONY: test-m4252 benchmark-m4252
test-m4252: build/libq8-test.so
	$(PYTHON) tools/benchmark-kernel.py $< --test
benchmark-m4252: build/libq8-test.so
	$(PYTHON) tools/benchmark-kernel.py $<
test-m4: test-m4252

# M4.2.5.3 experimental activation quantization (not production dispatch)
.PHONY: test-m4253 benchmark-m4253 test-m4253-sdot benchmark-m4253-sdot
build/libactivation-test.so: native/activation_q8.c native/activation_q8.h native/quant_q8.c $(Q8_HDR)
	mkdir -p build
	$(CC) -std=c11 -O3 -Wall -Wextra -Werror -shared -fPIC native/activation_q8.c native/quant_q8.c -lm -o $@
build/libactivation-sdot.so: native/activation_q8.c native/activation_q8.h native/quant_q8.c $(Q8_HDR)
	mkdir -p build
	$(CC) -std=c11 -O3 -Wall -Wextra -Werror -march=armv8.2-a+dotprod+fp16 -shared -fPIC native/activation_q8.c native/quant_q8.c -lm -o $@
test-m4253: build/libactivation-test.so
	$(PYTHON) tools/benchmark-activation.py $< --test
test-m4253-sdot: build/libactivation-sdot.so
	$(PYTHON) tools/benchmark-activation.py $< --test --require-sdot
benchmark-m4253: build/libactivation-test.so
	$(PYTHON) tools/benchmark-activation.py $<
benchmark-m4253-sdot: build/libactivation-sdot.so
	$(PYTHON) tools/benchmark-activation.py $< --require-sdot
test-m4: test-m4253

# M4.2.5.4 experimental vector accumulation and streaming reference
.PHONY: test-m4254 test-m4254-sdot benchmark-m4254-sdot
test-m4254: build/libactivation-test.so
	$(PYTHON) tools/benchmark-sdot.py $< --test
test-m4254-sdot: build/libactivation-sdot.so
	$(PYTHON) tools/benchmark-sdot.py $< --test --require-sdot
benchmark-m4254-sdot: build/libactivation-sdot.so
	$(PYTHON) tools/benchmark-sdot.py $< --require-sdot
test-m4: test-m4254

# M4.2.5.5 runtime dispatch; target architecture from compiler, not host uname.
MT_TARGET := $(shell $(CC) -dumpmachine)
MT_RUNTIME_FLAGS :=
MT_SPECIAL_OBJS :=
ifneq ($(and $(findstring aarch64,$(MT_TARGET)),$(findstring linux,$(MT_TARGET))),)
MT_RUNTIME_FLAGS := -DMT_RUNTIME_ARM
MT_SPECIAL_OBJS := build/quant_q8_special.o build/activation_q8_special.o
endif
MT_RUNTIME_OBJS := $(Q8_OBJ) build/activation_q8.o build/cpu_features.o $(MT_SPECIAL_OBJS)
MT_RUNTIME_HDR := $(Q8_HDR) native/activation_q8.h native/cpu_features.h
# M4.3.6.3c.4a: production extended activation objects, baseline-safe.
MT_RUNTIME_OBJS += build/activation_extended_q8.o build/activation_extended_dispatch.o
MT_RUNTIME_HDR += native/activation_extended_q8.h
ifneq ($(MT_SPECIAL_OBJS),)
MT_RUNTIME_OBJS += build/activation_extended_sdot.o
endif
build/activation_extended_q8.o build/activation_extended_dispatch.o: build/%.o: native/%.c $(MT_RUNTIME_HDR)
	mkdir -p build
	$(CC) -std=c11 -O3 -Wall -Wextra -Werror $(MT_RUNTIME_FLAGS) -c $< -o $@
build/activation_extended_sdot.o: native/activation_extended_sdot.c native/activation_extended_q8.h
	mkdir -p build
	$(CC) -std=c11 -O3 -Wall -Wextra -Werror -march=armv8.2-a+dotprod+fp16 -c $< -o $@
build/activation_q8.o: native/activation_q8.c native/activation_q8.h
	mkdir -p build
	$(CC) -std=c11 -O3 -Wall -Wextra -Werror -c $< -o $@
build/cpu_features.o: native/cpu_features.c $(MT_RUNTIME_HDR)
	mkdir -p build
	$(CC) -std=c11 -O3 -Wall -Wextra -Werror $(MT_RUNTIME_FLAGS) -c $< -o $@
build/quant_q8_special.o: native/quant_q8_special.c native/quant_q8.c $(Q8_HDR)
	mkdir -p build
	$(CC) -std=c11 -O3 -Wall -Wextra -Werror -march=armv8.2-a+dotprod+fp16 -c $< -o $@
build/activation_q8_special.o: native/activation_q8_special.c native/activation_q8.c native/activation_q8.h
	mkdir -p build
	$(CC) -std=c11 -O3 -Wall -Wextra -Werror -march=armv8.2-a+dotprod+fp16 -c $< -o $@
.PHONY: test-m4255-native test-m4255
test-m4255-native: $(MT_RUNTIME_OBJS)
	$(CC) -std=c11 -O3 -Wall -Wextra -Werror -Inative tests/test-runtime-dispatch.c $(MT_RUNTIME_OBJS) -lm -o build/test-runtime-dispatch
	./build/test-runtime-dispatch
test-m4255: gguf-fixtures test-m4255-native $(GGUF_OBJ) $(MAP_OBJ)
	$(call mhs-build,TestGGUFActivation,build/test-m4255,-itests,$(GGUF_HDR) $(MAP_HDR) $(MT_RUNTIME_HDR),$(GGUF_OBJ) $(MAP_OBJ) $(MT_RUNTIME_OBJS))
	./build/test-m4255
test-m4: test-m4255

# Rules from Makefile.m43
.PHONY: inspect-real-gguf test-m431 test-real-m431
inspect-real-gguf: $(GGUF_OBJ) $(MAP_OBJ)
	$(call mhs-build,InspectRealGGUF,build/inspect-real-gguf,-iapp,$(GGUF_HDR) $(MAP_HDR),$(GGUF_OBJ) $(MAP_OBJ))
test-m431: inspect-real-gguf
	$(PYTHON) tools/test-m431.py ./build/inspect-real-gguf
test-m4: test-m431
test-real-m431: inspect-real-gguf
	@test -f "$$SMOL" && test -f "$$QWEN" || { echo 'Set SMOL and QWEN environment variables'; exit 1; }
	./build/inspect-real-gguf "$$SMOL"
	./build/inspect-real-gguf "$$QWEN"

.PHONY: validate-embedding test-real-m432
validate-embedding: $(GGUF_OBJ) $(MAP_OBJ) $(Q8_OBJ)
	$(call mhs-build,ValidateEmbedding,build/validate-embedding,-iapp,$(GGUF_HDR) $(MAP_HDR) $(Q8_HDR),$(GGUF_OBJ) $(MAP_OBJ) $(Q8_OBJ))
test-real-m432: inspect-real-gguf validate-embedding
	@test -f "$$SMOL" && test -f "$$QWEN" || { echo 'Set SMOL and QWEN environment variables'; exit 1; }
	$(PYTHON) tools/test-m432.py ./build/inspect-real-gguf ./build/validate-embedding

.PHONY: validate-attention test-real-m433
validate-attention: $(GGUF_OBJ) $(MAP_OBJ) $(MT_RUNTIME_OBJS)
	$(call mhs-build,ValidateAttention,build/validate-attention,-iapp,$(GGUF_HDR) $(MAP_HDR) $(MT_RUNTIME_HDR),$(GGUF_OBJ) $(MAP_OBJ) $(MT_RUNTIME_OBJS))
test-real-m433: inspect-real-gguf validate-attention
	@test -f "$$SMOL" && test -f "$$QWEN" || { echo 'Set SMOL and QWEN environment variables'; exit 1; }
	$(PYTHON) tools/test-m433.py ./build/inspect-real-gguf ./build/validate-attention

.PHONY: validate-ffn test-real-m434
validate-ffn: $(GGUF_OBJ) $(MAP_OBJ) $(MT_RUNTIME_OBJS)
	$(call mhs-build,ValidateFFN,build/validate-ffn,-iapp,$(GGUF_HDR) $(MAP_HDR) $(MT_RUNTIME_HDR),$(GGUF_OBJ) $(MAP_OBJ) $(MT_RUNTIME_OBJS))
test-real-m434: inspect-real-gguf validate-ffn
	@test -f "$$SMOL" && test -f "$$QWEN" || { echo 'Set SMOL and QWEN environment variables'; exit 1; }
	$(PYTHON) tools/test-m434.py ./build/inspect-real-gguf ./build/validate-ffn

.PHONY: validate-quant-accuracy test-real-m435
validate-quant-accuracy: $(GGUF_OBJ) $(MAP_OBJ) $(MT_RUNTIME_OBJS)
	$(call mhs-build,ValidateQuantAccuracy,build/validate-quant-accuracy,-iapp,$(GGUF_HDR) $(MAP_HDR) $(MT_RUNTIME_HDR),$(GGUF_OBJ) $(MAP_OBJ) $(MT_RUNTIME_OBJS))
test-real-m435: validate-quant-accuracy
	@test -f "$$QWEN" || { echo 'Set QWEN environment variable'; exit 1; }
	$(PYTHON) tools/test-m435.py ./build/validate-quant-accuracy

.PHONY: validate-forward test-real-m436
validate-forward: $(GGUF_OBJ) $(MAP_OBJ) $(MT_RUNTIME_OBJS) build/forward_ops.o
	$(call mhs-build,ValidateForward,build/validate-forward,-iapp,$(GGUF_HDR) $(MAP_HDR) $(MT_RUNTIME_HDR) native/forward_ops.h,$(GGUF_OBJ) $(MAP_OBJ) $(MT_RUNTIME_OBJS) build/forward_ops.o)
test-real-m436: inspect-real-gguf validate-forward
	@test -f "$$SMOL" && test -f "$$QWEN" || { echo 'Set SMOL and QWEN environment variables'; exit 1; }
	$(PYTHON) tools/test-m436.py ./build/inspect-real-gguf ./build/validate-forward

.PHONY: validate-sequence test-real-m4362
validate-sequence: $(GGUF_OBJ) $(MAP_OBJ) $(MT_RUNTIME_OBJS) build/forward_ops.o $(VALIDATION_OBJ)
	$(call mhs-build,ValidateSequence,build/validate-sequence,-iapp,$(GGUF_HDR) $(MAP_HDR) $(MT_RUNTIME_HDR) native/forward_ops.h $(VALIDATION_HDR),$(GGUF_OBJ) $(MAP_OBJ) $(MT_RUNTIME_OBJS) build/forward_ops.o $(VALIDATION_OBJ))

test-real-m4362: inspect-real-gguf validate-sequence
	@test -f "$$SMOL" && test -f "$$QWEN" || { echo 'Set SMOL and QWEN environment variables'; exit 1; }
	$(PYTHON) tools/test-m4362.py ./build/inspect-real-gguf ./build/validate-sequence

build/forward_ops.o: native/forward_ops.c native/forward_ops.h
	mkdir -p build
	$(CC) -std=c11 -O3 -Wall -Wextra -Werror -ffp-contract=off -c $< -o $@

.PHONY: test-real-m4363
test-real-m4363: validate-sequence
	@test -f "$$SMOL" && test -f "$$QWEN" || { echo 'Set SMOL and QWEN environment variables'; exit 1; }
	$(PYTHON) tools/test-m4363.py ./build/validate-sequence

.PHONY: test-real-m4363b
test-real-m4363b: validate-sequence
	@test -f "$$QWEN" || { echo 'Set QWEN environment variable'; exit 1; }
	$(PYTHON) tools/test-m4363b.py ./build/validate-sequence

.PHONY: test-m4363c1 test-real-m4363c1
test-m4363c1:
	$(PYTHON) tools/quant-lab-m4363c1.py --self-test
test-real-m4363c1: inspect-real-gguf validate-sequence
	@test -f "$$QWEN" || { echo 'Set QWEN environment variable'; exit 1; }
	$(PYTHON) tools/quant-lab-m4363c1.py ./build/inspect-real-gguf ./build/validate-sequence

.PHONY: test-m4363c2
build/libactivation-extended.so: native/activation_extended_q8.c native/activation_extended_q8.h
	mkdir -p build
	$(CC) -std=c11 -O3 -Wall -Wextra -Werror -fPIC -shared $< -lm -o $@
test-m4363c2: build/libactivation-extended.so
	$(PYTHON) tools/test-m4363c2.py ./build/libactivation-extended.so

# M4.3.6.3c.3: isolated experimental shared library, baseline-safe dispatch.
EXT_FLAGS := -std=c11 -O3 -Wall -Wextra -Werror -fPIC
EXT_SRCS := native/activation_extended_q8.c native/activation_extended_dispatch.c native/activation_q8.c native/quant_q8.c native/cpu_features.c
EXT_PIC := $(patsubst native/%.c,build/ext-%.o,$(EXT_SRCS))
ifneq ($(MT_SPECIAL_OBJS),)
EXT_PIC += build/ext-quant_q8_special.o build/ext-activation_q8_special.o build/ext-activation_extended_sdot.o
endif
build/ext-%.o: native/%.c $(MT_RUNTIME_HDR) native/activation_extended_q8.h
	mkdir -p build
	$(CC) $(EXT_FLAGS) $(MT_RUNTIME_FLAGS) -c $< -o $@
build/ext-quant_q8_special.o: native/quant_q8.c
build/ext-activation_q8_special.o: native/activation_q8.c
build/ext-quant_q8_special.o build/ext-activation_q8_special.o build/ext-activation_extended_sdot.o: EXT_FLAGS += -march=armv8.2-a+dotprod+fp16
build/libactivation-fused.so: $(EXT_PIC)
	$(CC) -shared $^ -lm -o $@
.PHONY: test-m4363c3 test-m4363c3-sdot benchmark-m4363c3
test-m4363c3: build/libactivation-fused.so
	$(PYTHON) tools/benchmark-m4363c3.py $< --test
test-m4363c3-sdot: build/libactivation-fused.so
	$(PYTHON) tools/benchmark-m4363c3.py $< --test --require-sdot
benchmark-m4363c3: build/libactivation-fused.so
	$(PYTHON) tools/benchmark-m4363c3.py $< --require-sdot

.PHONY: test-m4363c3a test-m4363c3a-sdot benchmark-m4363c3a
test-m4363c3a: build/libactivation-fused.so
	$(PYTHON) tools/benchmark-m4363c3a.py $< --test
test-m4363c3a-sdot: build/libactivation-fused.so
	$(PYTHON) tools/benchmark-m4363c3a.py $< --test --require-sdot
benchmark-m4363c3a: build/libactivation-fused.so
	$(PYTHON) tools/benchmark-m4363c3a.py $< --require-sdot

.PHONY: test-m4363c4a test-real-m4363c4a
test-m4363c4a: test-m4255 test-m4363c2 test-m4363c3 test-m4363c3a
test-real-m4363c4a: validate-sequence
	@test -f "$$QWEN" && test -f "$$SMOL" || { echo 'Set QWEN and SMOL'; exit 1; }
	./build/validate-sequence "$$QWEN" --dual-int8 --quiet
	./build/validate-sequence "$$QWEN" --outlier-int8 --quiet
	./build/validate-sequence "$$QWEN" --int8 --quiet
	./build/validate-sequence "$$SMOL" --quiet

# M4.3.6.3c.4b.2: deterministic real-model accuracy gates.
.PHONY: test-m4363c4b test-m4363c4b-extended
test-m4363c4b: validate-sequence
	@test -f "$$QWEN" || { echo 'Set QWEN to a valid GGUF model'; exit 1; }
	$(PYTHON) tools/validate.py --suite accuracy --basic

test-m4363c4b-extended: validate-sequence
	@test -f "$$QWEN" || { echo 'Set QWEN to a valid GGUF model'; exit 1; }
	$(PYTHON) tools/validate.py --suite accuracy

# Rules from Makefile.m452
.PHONY: validate-session
validate-session: $(GGUF_OBJ) $(MAP_OBJ) $(MT_RUNTIME_OBJS) build/forward_ops.o $(VALIDATION_OBJ)
	$(call mhs-build,ValidateSession,build/validate-session,-iapp,$(GGUF_HDR) $(MAP_HDR) $(MT_RUNTIME_HDR) native/forward_ops.h $(VALIDATION_HDR),$(GGUF_OBJ) $(MAP_OBJ) $(MT_RUNTIME_OBJS) build/forward_ops.o $(VALIDATION_OBJ))


# Rules from Makefile.m453
.PHONY: validate-prefill
validate-prefill: $(GGUF_OBJ) $(MAP_OBJ) $(MT_RUNTIME_OBJS) build/forward_ops.o $(VALIDATION_OBJ)
	$(call mhs-build,ValidatePrefill,build/validate-prefill,-iapp,$(GGUF_HDR) $(MAP_HDR) $(MT_RUNTIME_HDR) native/forward_ops.h $(VALIDATION_HDR),$(GGUF_OBJ) $(MAP_OBJ) $(MT_RUNTIME_OBJS) build/forward_ops.o $(VALIDATION_OBJ))

# Rules from Makefile.m454
.PHONY: validate-lifecycle

validate-lifecycle: $(GGUF_OBJ) $(MAP_OBJ) $(MT_RUNTIME_OBJS) build/forward_ops.o
	$(call mhs-build,ValidateLifecycle,build/validate-lifecycle,-iapp,$(GGUF_HDR) $(MAP_HDR) $(MT_RUNTIME_HDR) native/forward_ops.h,$(GGUF_OBJ) $(MAP_OBJ) $(MT_RUNTIME_OBJS) build/forward_ops.o)

# Rules from Makefile.m454p1
.PHONY: validate-allocation

validate-allocation: $(GGUF_OBJ) $(MAP_OBJ) $(MT_RUNTIME_OBJS) build/forward_ops.o
	$(call mhs-build,ValidateAllocation,build/validate-allocation,-iapp,$(GGUF_HDR) $(MAP_HDR) $(MT_RUNTIME_HDR) native/forward_ops.h,$(GGUF_OBJ) $(MAP_OBJ) $(MT_RUNTIME_OBJS) build/forward_ops.o)

# Rules from Makefile.m455
.PHONY: benchmark-persistent

build/clock.o: native/clock.c native/clock.h
	mkdir -p build
	$(CC) -std=c11 -O3 -Wall -Wextra -Werror -c $< -o $@

benchmark-persistent: $(GGUF_OBJ) $(MAP_OBJ) $(MT_RUNTIME_OBJS) build/forward_ops.o build/clock.o
	$(call mhs-build,BenchmarkPersistent,build/benchmark-persistent,-iapp,$(GGUF_HDR) $(MAP_HDR) $(MT_RUNTIME_HDR) native/forward_ops.h native/clock.h,$(GGUF_OBJ) $(MAP_OBJ) $(MT_RUNTIME_OBJS) build/forward_ops.o build/clock.o)

# M4.6.5.2: deterministic token-ID and text generation.
.PHONY: generate-gguf-reference
build/generation.o: native/generation.c native/generation.h
	mkdir -p build
	$(CC) -std=c99 -O3 -Wall -Wextra -Werror -c $< -o $@
BPE_CFLAGS = $(shell pkg-config --cflags libpcre2-8 icu-uc)
BPE_LIBS = $(shell pkg-config --libs libpcre2-8 icu-uc) $(if $(filter Darwin,$(shell uname -s)),-lc++,-lstdc++)
build/bpe.o: native/bpe.cpp native/bpe.h
	mkdir -p build
	$(CXX) -std=c++17 -O3 -Wall -Wextra -Werror $(BPE_CFLAGS) -c $< -o $@
generate-gguf-reference: LDLIBS += $(BPE_LIBS)
generate-gguf-reference: build/bpe.o $(GGUF_OBJ) $(MAP_OBJ) $(MT_RUNTIME_OBJS) build/forward_ops.o build/generation.o
	$(call mhs-build,GenerateGGUF,build/generate-gguf-reference,-iapp,$(GGUF_HDR) $(MAP_HDR) $(MT_RUNTIME_HDR) native/forward_ops.h native/generation.h native/bpe.h,$(GGUF_OBJ) $(MAP_OBJ) $(MT_RUNTIME_OBJS) build/forward_ops.o build/generation.o build/bpe.o)
