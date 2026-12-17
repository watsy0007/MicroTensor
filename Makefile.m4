TOK_OBJ := build/tokenizer_compact.o build/bpe_incremental.o
TOK_HDR := native/tokenizer_compact.h native/bpe_incremental.h
GENERATE_MODULE := Generate
GENERATE_HEADERS = $(TOK_HDR)
GENERATE_OBJECTS = $(TOK_OBJ)
include Makefile.m3
.DEFAULT_GOAL := tokenizer-profile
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
