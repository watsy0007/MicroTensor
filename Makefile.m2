include Makefile.m1

.PHONY: test-m21
test-m21: build/storage.o build/session.o build/kernels.o
	$(MHS) -isrc -itests TestNNM2 -obuild/test-m21.c
	$(CC) -O3 $(RTS_FLAGS) -include "$(CURDIR)/native/storage.h" -include "$(CURDIR)/native/session.h" -include "$(CURDIR)/native/kernels.h" -c build/test-m21.c -o build/test-m21.o
	$(CC) -O3 $(RTS_FLAGS) "$(MHS_RTS)/main.c" "$(MHS_RTS)/eval.o" build/test-m21.o build/storage.o build/session.o build/kernels.o -lm -o build/test-m21
	./build/test-m21
.PHONY: test-m22
test-m22: build/storage.o build/session.o build/kernels.o
	$(MHS) -isrc -itests TestAttentionM2 -obuild/test-m22.c
	$(CC) -O3 $(RTS_FLAGS) -include "$(CURDIR)/native/storage.h" -include "$(CURDIR)/native/session.h" -include "$(CURDIR)/native/kernels.h" -c build/test-m22.c -o build/test-m22.o
	$(CC) -O3 $(RTS_FLAGS) "$(MHS_RTS)/main.c" "$(MHS_RTS)/eval.o" build/test-m22.o build/storage.o build/session.o build/kernels.o -lm -o build/test-m22
	./build/test-m22
.PHONY: test-m23
test-m23: build/storage.o build/session.o build/kernels.o
	$(MHS) -isrc -itests TestLlamaM2 -obuild/test-m23.c
	$(CC) -O3 $(RTS_FLAGS) -include "$(CURDIR)/native/storage.h" -include "$(CURDIR)/native/session.h" -include "$(CURDIR)/native/kernels.h" -c build/test-m23.c -o build/test-m23.o
	$(CC) -O3 $(RTS_FLAGS) "$(MHS_RTS)/main.c" "$(MHS_RTS)/eval.o" build/test-m23.o build/storage.o build/session.o build/kernels.o -lm -o build/test-m23
	./build/test-m23

build/checkpoint.o: native/checkpoint.c native/checkpoint.h
	mkdir -p build
	$(CC) -std=c99 -O3 -Wall -Wextra -Werror -c $< -o $@

build/byte_output.o: native/byte_output.c native/byte_output.h
	mkdir -p build
	$(CC) -O3 -c $< -o $@

M2_BYTE = build/byte_output.o

.PHONY: test-m24 inspect-model
M24_OBJECTS = build/storage.o build/session.o build/kernels.o build/checkpoint.o $(M2_BYTE)
M24_HEADERS = -include "$(CURDIR)/native/storage.h" -include "$(CURDIR)/native/session.h" -include "$(CURDIR)/native/kernels.h" -include "$(CURDIR)/native/checkpoint.h" -include "$(CURDIR)/native/byte_output.h"
test-m24: $(M24_OBJECTS)
	python3 tools/fixture-m24.py
	$(MHS) -isrc -itests TestCheckpointM2 -obuild/test-m24.c
	$(CC) -O3 $(RTS_FLAGS) $(M24_HEADERS) -c build/test-m24.c -o build/test-m24.o
	$(CC) -O3 $(RTS_FLAGS) "$(MHS_RTS)/main.c" "$(MHS_RTS)/eval.o" build/test-m24.o $(M24_OBJECTS) -lm -o build/test-m24
	./build/test-m24
inspect-model: $(M24_OBJECTS)
	$(MHS) -isrc -iapp InspectModel -obuild/inspect-model.c
	$(CC) -O3 $(RTS_FLAGS) $(M24_HEADERS) -c build/inspect-model.c -o build/inspect-model.o
	$(CC) -O3 $(RTS_FLAGS) "$(MHS_RTS)/main.c" "$(MHS_RTS)/eval.o" build/inspect-model.o $(M24_OBJECTS) -lm -o build/inspect-model

.PHONY: test-m25
test-m25: $(M24_OBJECTS)
	python3 tools/fixture-m25.py
	$(MHS) -isrc -itests TestKVM2 -obuild/test-m25.c
	$(CC) -O3 $(RTS_FLAGS) $(M24_HEADERS) -c build/test-m25.c -o build/test-m25.o
	$(CC) -O3 $(RTS_FLAGS) "$(MHS_RTS)/main.c" "$(MHS_RTS)/eval.o" build/test-m25.o $(M24_OBJECTS) -lm -o build/test-m25
	./build/test-m25

.PHONY: inspect-cache
inspect-cache: $(M24_OBJECTS)
	$(MHS) -isrc -iapp InspectCache -obuild/inspect-cache.c
	$(CC) -O3 $(RTS_FLAGS) $(M24_HEADERS) -c build/inspect-cache.c -o build/inspect-cache.o
	$(CC) -O3 $(RTS_FLAGS) "$(MHS_RTS)/main.c" "$(MHS_RTS)/eval.o" build/inspect-cache.o $(M24_OBJECTS) -lm -o build/inspect-cache

.PHONY: test-m26 generate
test-m26:
	mkdir -p build
	python3 tools/fixture-m26.py
	$(MHS) -isrc -itests TestGenerationM2 -obuild/test-m26.c
	$(CC) -O3 $(RTS_FLAGS) "$(MHS_RTS)/main.c" "$(MHS_RTS)/eval.o" build/test-m26.c -lm -o build/test-m26
	./build/test-m26
generate: $(M24_OBJECTS)
	$(MHS) -isrc -iapp Generate -obuild/generate.c
	$(CC) -O3 $(RTS_FLAGS) $(M24_HEADERS) -c build/generate.c -o build/generate.o
	$(CC) -O3 $(RTS_FLAGS) "$(MHS_RTS)/main.c" "$(MHS_RTS)/eval.o" build/generate.o $(M24_OBJECTS) -lm -o build/generate

.PHONY: dump-logits
dump-logits: $(M24_OBJECTS)
	$(MHS) -isrc -iapp DumpLogits -obuild/dump-logits.c
	$(CC) -O3 $(RTS_FLAGS) $(M24_HEADERS) -c build/dump-logits.c -o build/dump-logits.o
	$(CC) -O3 $(RTS_FLAGS) "$(MHS_RTS)/main.c" "$(MHS_RTS)/eval.o" build/dump-logits.o $(M24_OBJECTS) -lm -o build/dump-logits

build/profile.o: native/profile.c native/profile.h
	mkdir -p build
	$(CC) -std=c99 -O3 -Wall -Wextra -Werror -c $< -o $@

M2_PROFILE = build/profile.o

.PHONY: generate-utf8 test-utf8 benchmark-m2
generate-utf8: $(M24_OBJECTS)
	$(MHS) -isrc -iapp Generate -obuild/generate.c
	$(CC) -O3 $(RTS_FLAGS) $(M24_HEADERS) -include "$(CURDIR)/native/byte_output.h" -c build/generate.c -o build/generate.o
	$(CC) -O3 $(RTS_FLAGS) "$(MHS_RTS)/main.c" "$(MHS_RTS)/eval.o" build/generate.o $(M24_OBJECTS) -lm -o build/generate

test-utf8: $(M2_BYTE)
	$(MHS) -isrc -iapp TestUTF8 -obuild/test-utf8.c
	$(CC) -O3 $(RTS_FLAGS) -include "$(CURDIR)/native/byte_output.h" "$(MHS_RTS)/main.c" "$(MHS_RTS)/eval.o" build/test-utf8.c $(M2_BYTE) -lm -o build/test-utf8
	./build/test-utf8 > build/utf8.bin
	python3 -c 'from pathlib import Path; assert Path("build/utf8.bin").read_bytes() == bytes.fromhex("e4 bd a0 f0 9f 98 80"); print("UTF-8 OK")'

benchmark-m2: $(M24_OBJECTS) $(M2_PROFILE)
	$(MHS) -isrc -iapp BenchmarkM2 -obuild/benchmark-m2.c
	$(CC) -O3 $(RTS_FLAGS) $(M24_HEADERS) -include "$(CURDIR)/native/profile.h" -c build/benchmark-m2.c -o build/benchmark-m2.o
	$(CC) -O3 $(RTS_FLAGS) "$(MHS_RTS)/main.c" "$(MHS_RTS)/eval.o" build/benchmark-m2.o $(M24_OBJECTS) $(M2_PROFILE) -lm -o build/benchmark-m2

.PHONY: benchmark-detail
benchmark-detail: $(M24_OBJECTS) $(M2_PROFILE)
	python3 tools/prepare-profile.py
	$(CC) -std=c99 -O3 -Wall -Wextra -Werror -c native/detail_profile.c -o build/detail_profile.o
	$(MHS) -ibuild/profile-src -iapp BenchmarkDetail -obuild/benchmark-detail.c
	$(CC) -O3 $(RTS_FLAGS) $(M24_HEADERS) -include "$(CURDIR)/native/profile.h" -include "$(CURDIR)/native/detail_profile.h" -c build/benchmark-detail.c -o build/benchmark-detail.o
	$(CC) -O3 $(RTS_FLAGS) "$(MHS_RTS)/main.c" "$(MHS_RTS)/eval.o" build/benchmark-detail.o $(M24_OBJECTS) $(M2_PROFILE) build/detail_profile.o -lm -o build/benchmark-detail

.PHONY: test-profile-kv
test-profile-kv: benchmark-detail
	python3 tools/fixture-m25.py
	$(MHS) -ibuild/profile-src -itests TestKVM2 -obuild/test-profile-kv.c
	$(CC) -O3 $(RTS_FLAGS) $(M24_HEADERS) -include "$(CURDIR)/native/profile.h" -include "$(CURDIR)/native/detail_profile.h" "$(MHS_RTS)/main.c" "$(MHS_RTS)/eval.o" build/test-profile-kv.c $(M24_OBJECTS) $(M2_PROFILE) build/detail_profile.o -lm -o build/test-profile-kv
	./build/test-profile-kv

LLAMA2_DIR ?= vendor/llama2.c
.PHONY: benchmark-forward ref-benchmark baseline-runtime
benchmark-forward: $(M24_OBJECTS) $(M2_PROFILE)
	$(MHS) -isrc -iapp BenchmarkForward -obuild/benchmark-forward.c
	$(CC) -O3 $(RTS_FLAGS) $(M24_HEADERS) -include "$(CURDIR)/native/profile.h" "$(MHS_RTS)/main.c" "$(MHS_RTS)/eval.o" build/benchmark-forward.c $(M24_OBJECTS) $(M2_PROFILE) -lm -o build/benchmark-forward
ref-benchmark: $(M2_PROFILE)
	$(CC) -O3 -I"$(LLAMA2_DIR)" -Inative tools/ref-benchmark.c $(M2_PROFILE) -lm -o build/ref-benchmark
baseline-runtime: $(M2_PROFILE)
	$(MHS) -isrc -iapp BaselineRuntime -obuild/baseline-runtime.c
	$(CC) -O3 $(RTS_FLAGS) -include "$(CURDIR)/native/profile.h" "$(MHS_RTS)/main.c" "$(MHS_RTS)/eval.o" build/baseline-runtime.c $(M2_PROFILE) -lm -o build/baseline-runtime

