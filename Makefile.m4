include Makefile.m3
.DEFAULT_GOAL := tokenizer-profile
.PHONY: tokenizer-profile test-m4
tokenizer-profile: $(M30_OBJS)
	$(call mhs-build,TokenizerProfile,build/tokenizer-profile,-iapp,$(M30_HEADERS),$(M30_OBJS))
test-m4: test-m26
