.PHONY: test-m63-fusion-metal benchmark-m63-fusion-metal build-m63-fusion-metal
build-m63-fusion-metal:
	xcrun --sdk macosx clang -O3 -fobjc-arc -ffp-contract=off -DMETAL native/metal_plan.m -x objective-c tools/test_m63_fusion.c -framework Foundation -framework Metal -o build/test-m63-fusion-metal
test-m63-fusion-metal: build-m63-fusion-metal
	./build/test-m63-fusion-metal
benchmark-m63-fusion-metal: build-m63-fusion-metal
	./build/test-m63-fusion-metal --bench
