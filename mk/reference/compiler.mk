include mk/reference/legacy.mk

.PHONY: test-m60
test-m60: $(STORAGE_OBJS)
	$(call mhs-build,TestSymbolicFormulas,build/test-m60,-itests,$(STORAGE_HEADERS),$(STORAGE_OBJS))
	./build/test-m60

.PHONY: generate-m61 build-m61 test-m61 benchmark-m61
generate-m61: $(STORAGE_OBJS)
	$(call mhs-build,GenerateElementwiseC,build/generate-m61,-iapp -itests,$(STORAGE_HEADERS),$(STORAGE_OBJS))
	mkdir -p build/generated
	./build/generate-m61 > build/generated/m61.c.tmp
	mv build/generated/m61.c.tmp build/generated/m61.c
	$(CC) $(KERNEL_FLAGS) -Wall -Wextra -Werror -c build/generated/m61.c -o build/generated/m61.o
build-m61: generate-m61
	$(call mhs-build,TestElementwiseCodeGen,build/test-m61,-itests,$(STORAGE_HEADERS) native/generated_elementwise.h,$(STORAGE_OBJS) build/generated/m61.o)
test-m61: build-m61
	./build/test-m61
benchmark-m61: build-m61
	./build/test-m61 --bench

.PHONY: generate-m62
generate-m62: $(STORAGE_OBJS)
	$(call mhs-build,GenerateElementwiseMetal,build/generate-m62,-iapp -itests,$(STORAGE_HEADERS),$(STORAGE_OBJS))
	mkdir -p build/generated
	./build/generate-m62 > build/generated/m62.metal.tmp
	mv build/generated/m62.metal.tmp build/generated/m62.metal

.PHONY: generate-m64 test-m64 benchmark-m64 build-m64
generate-m64: $(STORAGE_OBJS)
	$(call mhs-build,GenerateCompilerTestKernels,build/generate-m64,-iapp -itests,$(STORAGE_HEADERS),$(STORAGE_OBJS))
	mkdir -p build/generated
	./build/generate-m64 > build/generated/m64.c.tmp
	mv build/generated/m64.c.tmp build/generated/m64.c
	./build/generate-m64 metal > build/generated/m64.metal.tmp
	mv build/generated/m64.metal.tmp build/generated/m64.metal
	$(CC) -O3 -ffp-contract=off -c build/generated/m64.c -o build/generated/m64.o
build-m64: generate-m64
	$(call mhs-build,TestCompilerContracts,build/test-m64,-itests,$(STORAGE_HEADERS) native/generated_elementwise.h native/compiler_validation.h,$(STORAGE_OBJS) build/generated/m64.o)
test-m64: build-m64
	./build/test-m64
benchmark-m64: build-m64
	./build/test-m64 --bench
