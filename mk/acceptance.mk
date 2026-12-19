.PHONY: accept-cpu
accept-cpu: $(GGUF_OBJ) $(MAP_OBJ) $(MT_RUNTIME_OBJS) build/forward_ops.o $(VALIDATION_OBJ)
	$(call mhs-build,AcceptCPU,build/accept-cpu,-iapp,$(GGUF_HDR) $(MAP_HDR) $(MT_RUNTIME_HDR) native/forward_ops.h $(VALIDATION_HDR),$(GGUF_OBJ) $(MAP_OBJ) $(MT_RUNTIME_OBJS) build/forward_ops.o $(VALIDATION_OBJ))
