include mk/reference/m54.mk
.PHONY: metal-benchmark-export metal-benchmark-build
metal-benchmark-export: export
	$(MHS) -isrc -iapp BenchmarkMetal -o$(OUT)/benchmark-metal.c
metal-benchmark-build:
	$(CC) -arch arm64 -O3 -Wall -Wextra -fobjc-arc -Inative -c native/metal_plan.m -o $(OUT)/metal-plan.o
	$(CC) $(FLAGS) -c $(RTS)/eval.c -o $(OUT)/eval.o
	$(CC) $(FLAGS) $(HEADERS54) -include native/clock.h -c $(OUT)/benchmark-metal.c -o $(OUT)/benchmark-metal.o
	$(CC) $(FLAGS) $(RTS)/main.c $(OUT)/eval.o $(wildcard $(RTS)/eval_asm.S) $(OUT)/benchmark-metal.o $(OUT)/metal-plan.o $(NATIVE54) native/clock.c -framework Foundation -framework Metal -lm -o $(OUT)/benchmark-persistent
