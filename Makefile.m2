
.DEFAULT_GOAL := test-m2

include Makefile.m1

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

