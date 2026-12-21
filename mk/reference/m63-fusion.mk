include mk/reference/compiler.mk
.PHONY: generate-m63-fusion test-m63-fusion benchmark-m63-fusion
generate-m63-fusion: $(STORAGE_OBJS)
	$(call mhs-build,GenerateRowFusionKernels,build/generate-m63-fusion,-iapp,$(STORAGE_HEADERS),$(STORAGE_OBJS))
	mkdir -p build/generated
	./build/generate-m63-fusion > build/generated/m63-fusion.c
	./build/generate-m63-fusion metal > build/generated/m63-fusion.metal
	$(CC) -O3 -ffp-contract=off build/generated/m63-fusion.c tools/test_m63_fusion.c -lm -o build/test-m63-fusion
test-m63-fusion: generate-m63-fusion
	./build/test-m63-fusion
benchmark-m63-fusion: generate-m63-fusion
	./build/test-m63-fusion --bench
