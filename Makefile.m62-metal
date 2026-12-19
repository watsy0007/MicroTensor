.PHONY: test-m62-metal
test-m62-metal:
	xcrun --sdk macosx clang -O3 -fobjc-arc native/metal_plan.m tools/test_m62.m -framework Foundation -framework Metal -o build/test-m62-metal
	./build/test-m62-metal
