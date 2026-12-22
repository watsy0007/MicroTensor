# Independent of MicroHs, model files and the production build.
CFLAGS ?= -O3
sources = tests/projection.c native/projection.c native/storage.c native/session.c native/quant_q8.c
.PHONY: test bench
test bench:
	@mkdir -p build
	$(CC) -std=c99 $(CFLAGS) -ffp-contract=off -Inative $(sources) -lm -o build/projection
	@build/projection $@

.PHONY: dual
dual:
	@mkdir -p build
	$(CC) -std=c99 $(CFLAGS) -ffp-contract=off -march=armv8.2-a+dotprod+fp16 -DMT_BENCH_DUAL_PAIR -c native/activation_extended_sdot.c -o build/dual-pair.o
	$(CC) -std=c99 $(CFLAGS) -ffp-contract=off -Inative tests/dual_pair.c native/activation_extended_q8.c build/dual-pair.o -lm -o build/dual-pair
	@build/dual-pair

.PHONY: metal-projection
metal-projection:
	@mkdir -p build
	xcrun --sdk macosx clang -O3 -arch arm64 -fobjc-arc -Inative tests/metal_projection.m -framework Foundation -framework Metal -o build/metal-projection
	@build/metal-projection
