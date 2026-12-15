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

.PHONY: test-m24 inspect-model
M24_OBJECTS = build/storage.o build/session.o build/kernels.o build/checkpoint.o build/byte_output.o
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
