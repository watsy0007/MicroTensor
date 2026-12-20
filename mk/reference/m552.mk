include mk/reference/m54.mk
.PHONY: accept-metal-export accept-metal-build
accept-metal-export: export
	$(MHS) -isrc -iapp AcceptMetal -o$(OUT)/accept-metal.c
accept-metal-build:
	$(CC) -arch arm64 -O3 -Wall -Wextra -fobjc-arc -Inative -c native/metal_plan.m -o $(OUT)/metal-plan.o
	$(CC) $(FLAGS) -c $(RTS)/eval.c -o $(OUT)/eval.o
	$(CC) $(FLAGS) $(HEADERS54) -c $(OUT)/accept-metal.c -o $(OUT)/accept-metal.o
	$(CC) $(FLAGS) $(RTS)/main.c $(OUT)/eval.o $(wildcard $(RTS)/eval_asm.S) $(OUT)/accept-metal.o $(OUT)/metal-plan.o $(NATIVE54) -framework Foundation -framework Metal -lm -o $(OUT)/accept-metal
