include mk/reference/m54.mk
PKG_CONFIG ?= pkg-config
CXX_MAC := xcrun --sdk macosx clang++
BPE_FLAGS = $(shell $(PKG_CONFIG) --cflags libpcre2-8 icu-uc)
BPE_LINK = $(shell $(PKG_CONFIG) --libs libpcre2-8 icu-uc)
.PHONY: metal-generate-export metal-generate-build
metal-generate-export: metal-gguf-export
	$(MHS) -isrc -iapp GenerateMetalGGUF -o$(OUT)/generate-metal-gguf.c
metal-generate-build: metal-gguf-build
	$(PKG_CONFIG) --exists libpcre2-8 icu-uc
	$(CXX_MAC) -arch arm64 -std=c++17 -O3 $(BPE_FLAGS) -c native/bpe.cpp -o $(OUT)/bpe.o
	$(CC) $(FLAGS) $(HEADERS54) -include native/bpe.h -include native/generation.h -c $(OUT)/generate-metal-gguf.c -o $(OUT)/generate-metal-gguf.o
	$(CC) $(FLAGS) $(RTS)/main.c $(OUT)/eval.o $(wildcard $(RTS)/eval_asm.S) $(OUT)/generate-metal-gguf.o $(OUT)/metal-plan.o $(NATIVE54) native/generation.c $(OUT)/bpe.o $(BPE_LINK) -lc++ -framework Foundation -framework Metal -lm -o $(OUT)/generate-gguf-reference
