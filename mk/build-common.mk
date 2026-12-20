include mk/microhs.mk
WIDTHS ?= 64 128 576 1024
HS_SRC := $(shell find src -name '*.hs' -type f | sort)
C1 := build/c1
GEN := $(C1)/cpu/generated
METAL_GEN := build/macos/generated
# Compare configuration contents rather than touching stamps on every invocation.
quote = '$(subst ','"'"',$(1))'
.PHONY: c1-force
c1-force:
define config
	@mkdir -p $(@D)
	@printf '%s\n' $(call quote,$(1)) > $@.tmp
	@cmp -s $@.tmp $@ && rm $@.tmp || mv $@.tmp $@
endef
$(C1)/mhs.config: c1-force
	$(call config,$(shell cksum mk/build-common.mk)|$(MHS)|$(MHS_VERSION)|$(MHS_SOURCE)|$(shell command -v $(MHS) 2>/dev/null)|$(shell $(MHS) --version 2>/dev/null))
$(C1)/widths.config: c1-force
	$(call config,$(WIDTHS))
# Whole-program MicroHs export: conservative source dependencies.
define hs_export
$(1): app/$(2).hs $(HS_SRC) $(C1)/mhs.config
	@mkdir -p $$(@D)
	$$(MHS) -isrc -iapp $(2) -o$$@.tmp.c
	mv $$@.tmp.c $$@
endef
$(eval $(call hs_export,$(C1)/cpu/GenerateM642.c,GenerateM642))
$(eval $(call hs_export,$(C1)/cpu/M642CPU.c,M642CPU))
$(eval $(call hs_export,$(C1)/cpu/GenerateGGUFM643.c,GenerateGGUFM643))
ifneq ($(filter metal-export,$(MAKECMDGOALS)),)
$(eval $(call hs_export,build/macos/m642-metal.c,M642Metal))
$(eval $(call hs_export,build/macos/generate-gguf-m643.c,GenerateMetalGGUFM643))
endif
# Host-only builds consume exported files; never invoke MicroHs on macOS.
ifeq ($(filter metal check-metal bench-metal smoke-metal,$(MAKECMDGOALS)),)
$(GEN)/m642.c: $(C1)/cpu/GenerateM642 $(C1)/widths.config
	@mkdir -p $(@D)
	$< c $(WIDTHS) > $@.tmp
	mv $@.tmp $@
$(GEN)/kernel_table.h: $(C1)/cpu/GenerateM642 $(C1)/widths.config
	@mkdir -p $(@D)
	$< header $(WIDTHS) > $@.tmp
	mv $@.tmp $@
$(METAL_GEN)/kernel_table.h: $(GEN)/kernel_table.h
	@mkdir -p $(@D)
	cp $< $@.tmp
	mv $@.tmp $@

endif
