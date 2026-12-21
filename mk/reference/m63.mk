include mk/reference/compiler.mk
.PHONY: generate-m63 test-m63 benchmark-m63
generate-m63: $(STORAGE_OBJS)
	$(call mhs-build,GenerateReductionKernels,build/generate-m63,-iapp,$(STORAGE_HEADERS),$(STORAGE_OBJS))
	mkdir -p build/generated
	./build/generate-m63 > build/generated/m63.c
	./build/generate-m63 metal > build/generated/m63.metal
	./build/generate-m63 ids > build/generated/m63_ids.h
	$(CC) -O3 -ffp-contract=off build/generated/m63.c tools/test_m63.c -lm -o build/test-m63
test-m63: generate-m63
	./build/test-m63
benchmark-m63: generate-m63
	./build/test-m63 --bench
