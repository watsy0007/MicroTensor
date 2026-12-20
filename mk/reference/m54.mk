include mk/reference/macos.mk
NATIVE54 := native/gguf_map.c native/gguf_scan.c native/quant_q8.c native/validation.c
HEADERS54 := -include native/metal_plan.h -include native/gguf_map.h -include native/gguf_scan.h -include native/quant_q8.h -include native/validation.h
.PHONY: metal-gguf-export metal-gguf-build
metal-gguf-export: export
	$(MHS) -isrc -iapp ValidateMetalGGUF -o$(OUT)/validate-metal-gguf.c
metal-gguf-build:
	test -f $(OUT)/validate-metal-gguf.c
	$(CC) -arch arm64 -O3 -Wall -Wextra -fobjc-arc -Inative -c native/metal_plan.m -o $(OUT)/metal-plan.o
	$(CC) $(FLAGS) -c $(RTS)/eval.c -o $(OUT)/eval.o
	$(CC) $(FLAGS) $(HEADERS54) -c $(OUT)/validate-metal-gguf.c -o $(OUT)/validate-metal-gguf.o
	$(CC) $(FLAGS) $(RTS)/main.c $(OUT)/eval.o $(wildcard $(RTS)/eval_asm.S) $(OUT)/validate-metal-gguf.o $(OUT)/metal-plan.o $(NATIVE54) -framework Foundation -framework Metal -lm -o $(OUT)/validate-metal-gguf
