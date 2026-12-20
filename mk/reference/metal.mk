CC := xcrun --sdk macosx clang
OUT := build/reference/macos

MHS ?= mhs

METAL_RTS := $(OUT)/runtime

METAL_RTS_FLAGS := -arch arm64 -O3 \
	-D__MHS__ -pthread \
	-I$(METAL_RTS) \
	-I$(METAL_RTS)/unix


.PHONY: metal-check
metal-check:
	mkdir -p $(OUT)
	$(CC) -arch arm64 -O3 -Wall -Wextra -fobjc-arc -Inative -c native/metal_runtime.m -o $(OUT)/metal-runtime.o
	$(CC) -arch arm64 -O3 -Wall -Wextra -Inative tools/metal_runtime_test.c $(OUT)/metal-runtime.o -framework Foundation -framework Metal -o $(OUT)/metal-runtime-test
	$(OUT)/metal-runtime-test

.PHONY: metal-export metal-hs-check

metal-export:
	$(MAKE) -f mk/reference/macos.mk export
	$(MHS) -isrc -iapp ValidateMetal \
		-o$(OUT)/validate-metal.c

metal-hs-check:
	test -f $(OUT)/validate-metal.c
	test -f $(METAL_RTS)/eval.c
	$(CC) -arch arm64 -O3 -Wall -Wextra \
		-fobjc-arc -Inative \
		-c native/metal_runtime.m \
		-o $(OUT)/metal-runtime.o
	$(CC) $(METAL_RTS_FLAGS) \
		-c $(METAL_RTS)/eval.c \
		-o $(OUT)/eval.o
	$(CC) $(METAL_RTS_FLAGS) \
		-include native/metal_runtime.h \
		-c $(OUT)/validate-metal.c \
		-o $(OUT)/validate-metal.o
	$(CC) $(METAL_RTS_FLAGS) \
		$(METAL_RTS)/main.c \
		$(OUT)/eval.o \
		$(wildcard $(METAL_RTS)/eval_asm.S) \
		$(OUT)/validate-metal.o \
		$(OUT)/metal-runtime.o \
		-framework Foundation \
		-framework Metal \
		-lm -o $(OUT)/validate-metal
	$(OUT)/validate-metal
