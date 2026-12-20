SHELL := /bin/sh
OUT := build/reference/macos
MHS ?= mhs
RTS := $(OUT)/runtime
CC := xcrun --sdk macosx clang
FLAGS := -arch arm64 -O3 -D__MHS__ -pthread -I$(RTS) -I$(RTS)/unix
.PHONY: export metal-native metal-smoke
export:
	@test -n "$$MHS_SOURCE" || { echo 'Enter nix develop first'; exit 1; }
	mkdir -p $(OUT)
	$(MHS) -iapp MetalSmoke -o$(OUT)/metal-smoke.c
	rm -rf $(RTS)
	cp -RL "$$MHS_SOURCE/src/runtime" $(RTS)
	chmod -R u+w $(RTS)
	find $(RTS) -name '*.o' -delete
metal-native:
	@test "$$(uname -s)" = Darwin && test "$$(uname -m)" = arm64
	mkdir -p $(OUT)
	$(CC) -fobjc-arc native/metal_smoke.m -framework Foundation -framework Metal -c -o $(OUT)/metal-smoke-native.o
	$(CC) -arch arm64 tools/metal_native_main.c $(OUT)/metal-smoke-native.o -framework Foundation -framework Metal -o $(OUT)/metal-native
	$(OUT)/metal-native
metal-smoke: metal-native
	@test -f $(RTS)/eval.c && test -f $(OUT)/metal-smoke.c
	$(CC) $(FLAGS) -c $(RTS)/eval.c -o $(OUT)/eval.o
	$(CC) $(FLAGS) -include native/metal_smoke.h -c $(OUT)/metal-smoke.c -o $(OUT)/metal-smoke.o
	$(CC) $(FLAGS) $(RTS)/main.c $(OUT)/eval.o $(wildcard $(RTS)/eval_asm.S) $(OUT)/metal-smoke.o $(OUT)/metal-smoke-native.o -framework Foundation -framework Metal -lm -o $(OUT)/metal-smoke
	$(OUT)/metal-smoke
