include Makefile.m3
.DEFAULT_GOAL := tokenizer-profile
.PHONY: tokenizer-profile test-m4
tokenizer-profile: $(M30_OBJS)
	$(call mhs-build,TokenizerProfile,build/tokenizer-profile,-iapp,$(M30_HEADERS),$(M30_OBJS))
test-m4: test-compact

# M4.0 Compact vocabulary
TOK_OBJ := build/tokenizer_compact.o build/bpe_incremental.o
TOK_HDR := native/tokenizer_compact.h native/bpe_incremental.h
.PHONY: tokenizer-profile-compact generate-compact test-compact
build/tokenizer_compact.o: native/tokenizer_compact.c $(TOK_HDR)
	mkdir -p build
	$(CC) -std=c11 -O3 -Wall -Wextra -Werror -c $< -o $@
build/bpe_incremental.o: native/bpe_incremental.c $(TOK_HDR)
	mkdir -p build
	$(CC) -std=c11 -O3 -Wall -Wextra -Werror -c $< -o $@
tokenizer-profile-compact: $(M30_OBJS) $(TOK_OBJ)
	$(call mhs-build,TokenizerProfileCompact,build/tokenizer-profile-compact,-iapp,$(M30_HEADERS) $(TOK_HDR),$(M30_OBJS) $(TOK_OBJ))
generate-compact: $(M24_OBJECTS) $(TOK_OBJ)
	$(call mhs-build,GenerateCompact,build/generate-compact,-iapp,$(M24_HEADERS) $(TOK_HDR),$(M24_OBJECTS) $(TOK_OBJ))
test-compact: test-m26 $(TOK_OBJ)
	$(call mhs-build,TestCompactTokenizer,build/test-compact,-itests,$(TOK_HDR),$(TOK_OBJ))
	./build/test-compact
