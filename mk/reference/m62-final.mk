.PHONY: test-m62-all benchmark-m62-all
build/test-m62-all: native/metal_plan.m native/metal_plan.h native/metal_runtime.m native/metal_runtime.h tools/test_m62_all.m
	mkdir -p build
	xcrun --sdk macosx clang -O3 -fobjc-arc -ffp-contract=off native/metal_plan.m tools/test_m62_all.m -framework Foundation -framework Metal -o $@
test-m62-all: build/test-m62-all
	./build/test-m62-all
benchmark-m62-all: build/test-m62-all
	./build/test-m62-all --bench
