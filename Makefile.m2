include Makefile.m1

.PHONY: test-m21
test-m21: build/storage.o build/session.o build/kernels.o
	$(MHS) -isrc -itests TestNNM2 -obuild/test-m21.c
	$(CC) -O3 $(RTS_FLAGS) -include "$(CURDIR)/native/storage.h" -include "$(CURDIR)/native/session.h" -include "$(CURDIR)/native/kernels.h" -c build/test-m21.c -o build/test-m21.o
	$(CC) -O3 $(RTS_FLAGS) "$(MHS_RTS)/main.c" "$(MHS_RTS)/eval.o" build/test-m21.o build/storage.o build/session.o build/kernels.o -lm -o build/test-m21
	./build/test-m21
.PHONY: test-m22
test-m22: build/storage.o build/session.o build/kernels.o
	$(MHS) -isrc -itests TestAttentionM2 -obuild/test-m22.c
	$(CC) -O3 $(RTS_FLAGS) -include "$(CURDIR)/native/storage.h" -include "$(CURDIR)/native/session.h" -include "$(CURDIR)/native/kernels.h" -c build/test-m22.c -o build/test-m22.o
	$(CC) -O3 $(RTS_FLAGS) "$(MHS_RTS)/main.c" "$(MHS_RTS)/eval.o" build/test-m22.o build/storage.o build/session.o build/kernels.o -lm -o build/test-m22
	./build/test-m22
.PHONY: test-m23
test-m23: build/storage.o build/session.o build/kernels.o
	$(MHS) -isrc -itests TestLlamaM2 -obuild/test-m23.c
	$(CC) -O3 $(RTS_FLAGS) -include "$(CURDIR)/native/storage.h" -include "$(CURDIR)/native/session.h" -include "$(CURDIR)/native/kernels.h" -c build/test-m23.c -o build/test-m23.o
	$(CC) -O3 $(RTS_FLAGS) "$(MHS_RTS)/main.c" "$(MHS_RTS)/eval.o" build/test-m23.o build/storage.o build/session.o build/kernels.o -lm -o build/test-m23
	./build/test-m23
