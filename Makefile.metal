CC := xcrun --sdk macosx clang
OUT := build/macos
.PHONY: metal-check
metal-check:
	mkdir -p $(OUT)
	$(CC) -arch arm64 -O3 -Wall -Wextra -fobjc-arc -Inative -c native/metal_runtime.m -o $(OUT)/metal-runtime.o
	$(CC) -arch arm64 -O3 -Wall -Wextra -Inative tools/metal_runtime_test.c $(OUT)/metal-runtime.o -framework Foundation -framework Metal -o $(OUT)/metal-runtime-test
	$(OUT)/metal-runtime-test
