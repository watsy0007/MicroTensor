include mk/microhs.mk
WIDTHS ?= 64 128 576 1024
HS_SRC := $(shell find src -name '*.hs' -type f | sort)
OBJ_ROOT := build/obj
GEN := $(OBJ_ROOT)/cpu/generated
METAL_GEN := build/macos/generated
# Compare configuration contents rather than touching stamps on every invocation.
quote = '$(subst ','"'"',$(1))'
.PHONY: config-force
config-force:
define config
	@mkdir -p $(@D)
	@printf '%s\n' $(call quote,$(1)) > $@.tmp
	@cmp -s $@.tmp $@ && rm $@.tmp || mv $@.tmp $@
endef
$(OBJ_ROOT)/mhs.config: config-force
	$(call config,$(shell cksum mk/build-common.mk)|$(MHS)|$(MHS_VERSION)|$(MHS_SOURCE)|$(shell command -v $(MHS) 2>/dev/null)|$(shell $(MHS) --version 2>/dev/null))
$(OBJ_ROOT)/widths.config: config-force
	$(call config,$(WIDTHS))
# Whole-program MicroHs export: conservative source dependencies.
define hs_export
$(1): app/$(2).hs $(HS_SRC) $(OBJ_ROOT)/mhs.config
	@mkdir -p $$(@D)
	$$(MHS) -isrc -iapp $(2) -o$$@.tmp.c
	mv $$@.tmp.c $$@
endef
$(eval $(call hs_export,$(OBJ_ROOT)/cpu/GenerateKernels.c,GenerateKernels))
$(eval $(call hs_export,$(OBJ_ROOT)/cpu/ValidateCPU.c,ValidateCPU))
$(eval $(call hs_export,$(OBJ_ROOT)/cpu/GenerateCPU.c,GenerateCPU))
ifneq ($(filter metal-export,$(MAKECMDGOALS)),)
$(eval $(call hs_export,build/macos/validate-runtime.c,ValidateMetalRuntime))
$(eval $(call hs_export,build/macos/generate-gguf.c,GenerateMetal))
endif
# Host-only builds consume exported files; never invoke MicroHs on macOS.
ifeq ($(filter metal check-metal bench-metal smoke-metal metal-check bench-last-metal,$(MAKECMDGOALS)),)
$(GEN)/kernels.c: $(OBJ_ROOT)/cpu/GenerateKernels $(OBJ_ROOT)/widths.config
	@mkdir -p $(@D)
	$< c $(WIDTHS) > $@.tmp
	mv $@.tmp $@
$(GEN)/kernel_table.h: $(OBJ_ROOT)/cpu/GenerateKernels $(OBJ_ROOT)/widths.config
	@mkdir -p $(@D)
	$< header $(WIDTHS) > $@.tmp
	mv $@.tmp $@
$(METAL_GEN)/kernel_table.h: $(GEN)/kernel_table.h
	@mkdir -p $(@D)
	cp $< $@.tmp
	mv $@.tmp $@

endif
