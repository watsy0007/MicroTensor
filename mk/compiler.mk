include mk/legacy.mk

.PHONY: test-m60
test-m60: $(STORAGE_OBJS)
	$(call mhs-build,TestFormulaM60,build/test-m60,-itests,$(STORAGE_HEADERS),$(STORAGE_OBJS))
	./build/test-m60

.PHONY: generate-m61 build-m61 test-m61 benchmark-m61
generate-m61: $(STORAGE_OBJS)
	$(call mhs-build,GenerateM61,build/generate-m61,-iapp -itests,$(STORAGE_HEADERS),$(STORAGE_OBJS))
	mkdir -p build/generated
	./build/generate-m61 > build/generated/m61.c.tmp
	mv build/generated/m61.c.tmp build/generated/m61.c
	$(CC) $(KERNEL_FLAGS) -Wall -Wextra -Werror -c build/generated/m61.c -o build/generated/m61.o
build-m61: generate-m61
	$(call mhs-build,TestCodeGenM61,build/test-m61,-itests,$(STORAGE_HEADERS) native/generated_m61.h,$(STORAGE_OBJS) build/generated/m61.o)
test-m61: build-m61
	./build/test-m61
benchmark-m61: build-m61
	./build/test-m61 --bench

.PHONY: generate-m62
generate-m62: $(STORAGE_OBJS)
	$(call mhs-build,GenerateM62,build/generate-m62,-iapp -itests,$(STORAGE_HEADERS),$(STORAGE_OBJS))
	mkdir -p build/generated
	./build/generate-m62 > build/generated/m62.metal.tmp
	mv build/generated/m62.metal.tmp build/generated/m62.metal

.PHONY: generate-m64 test-m64 benchmark-m64 build-m64
generate-m64: $(STORAGE_OBJS)
	$(call mhs-build,GenerateM64,build/generate-m64,-iapp -itests,$(STORAGE_HEADERS),$(STORAGE_OBJS))
	mkdir -p build/generated
	./build/generate-m64 > build/generated/m64.c.tmp
	mv build/generated/m64.c.tmp build/generated/m64.c
	./build/generate-m64 metal > build/generated/m64.metal.tmp
	mv build/generated/m64.metal.tmp build/generated/m64.metal
	$(CC) -O3 -ffp-contract=off -c build/generated/m64.c -o build/generated/m64.o
build-m64: generate-m64
	$(call mhs-build,TestM64,build/test-m64,-itests,$(STORAGE_HEADERS) native/generated_m61.h native/validate_m64.h,$(STORAGE_OBJS) build/generated/m64.o)
test-m64: build-m64
	./build/test-m64
benchmark-m64: build-m64
	./build/test-m64 --bench

WIDTHS ?= 64 128 576 1024
.PHONY: generate-m642 build-m642-cpu export-m642-metal
M642_HEADERS = $(GGUF_HDR) $(MAP_HDR) $(MT_RUNTIME_HDR) native/forward_ops.h $(VALIDATION_HDR) native/clock.h native/generated_kernels.h
M642_OBJECTS = $(GGUF_OBJ) $(MAP_OBJ) $(MT_RUNTIME_OBJS) build/forward_ops.o $(VALIDATION_OBJ) build/clock.o

generate-m642: $(STORAGE_OBJS)
	$(call mhs-build,GenerateKernels,build/generate-kernels,-iapp,$(STORAGE_HEADERS),$(STORAGE_OBJS))
	mkdir -p build/generated
	./build/generate-kernels c $(WIDTHS) > build/generated/kernels.c.tmp
	./build/generate-kernels header $(WIDTHS) > build/generated/kernel_table.h.tmp
	mv build/generated/kernels.c.tmp build/generated/kernels.c
	mv build/generated/kernel_table.h.tmp build/generated/kernel_table.h
	$(CC) -O3 -ffp-contract=off -c build/generated/kernels.c -o build/generated/kernels.o

build-m642-cpu build-m643-cpu: CPPFLAGS += -Ibuild/generated
build-m642-cpu: generate-m642 $(M642_OBJECTS)
	$(call mhs-build,ValidateCPU,build/validate-runtime,-iapp,$(M642_HEADERS),$(M642_OBJECTS) build/generated/kernels.o)

export-m642-metal: generate-m642
	$(MAKE) -f Makefile.macos export
	$(MHS) -isrc -iapp ValidateMetalRuntime -obuild/macos/validate-runtime.c

.PHONY: build-m643-cpu export-m643-metal
build-m643-cpu: LDLIBS += $(BPE_LIBS)
build-m643-cpu: build-m642-cpu build/bpe.o build/generation.o
	$(call mhs-build,GenerateCPU,build/generate-gguf,-iapp,$(M642_HEADERS) native/generation.h native/bpe.h,$(M642_OBJECTS) build/generated/kernels.o build/generation.o build/bpe.o)
export-m643-metal: export-m642-metal
	$(MHS) -isrc -iapp GenerateMetal -obuild/macos/generate-gguf.c
