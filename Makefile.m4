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

# M4.1.1 GGUF header and bounded binary reader
.PHONY: inspect-gguf test-m411 gguf-fixtures
inspect-gguf:
	mkdir -p build
	$(MHS) -isrc -iapp InspectGGUF -obuild/inspect-gguf
gguf-fixtures:
	$(PYTHON) tools/generate-gguf-fixtures.py
test-m411: gguf-fixtures
	$(MHS) -isrc -itests TestGGUFHeader -obuild/test-m411
	./build/test-m411
test-m4: test-m411

# M4.1.2 typed metadata scanner
.PHONY: test-m412
test-m412: gguf-fixtures
	$(MHS) -isrc -itests TestGGUFMetadata -obuild/test-m412
	./build/test-m412
test-m4: test-m412

.PHONY: test-m4121
test-m4121: gguf-fixtures
	$(MHS) -isrc -itests TestGGUFReader -obuild/test-m4121
	./build/test-m4121
test-m4: test-m4121
