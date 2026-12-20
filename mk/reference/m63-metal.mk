.PHONY: test-m63-metal benchmark-m63-metal build-m63-metal
build-m63-metal:
	xcrun --sdk macosx clang -O3 -fobjc-arc -ffp-contract=off -DMETAL native/metal_plan.m -x objective-c tools/test_m63.c -framework Foundation -framework Metal -o build/test-m63-metal
test-m63-metal: build-m63-metal
	./build/test-m63-metal
benchmark-m63-metal: build-m63-metal
	./build/test-m63-metal --bench
