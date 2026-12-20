# Shared MicroHs build configuration.

MHS ?= mhs
CC ?= cc

MHS_PATH := $(shell command -v $(MHS) 2>/dev/null)
ifneq ($(MHS_PATH),)
ifndef MHS_VERSION
MHS_VERSION := $(shell $(MHS) --version | awk '{gsub(/,/, "", $$3); print $$3}')
endif
endif

MHS_RTS ?= $(HOME)/.mcabal/mhs-$(MHS_VERSION)/packages/MicroHs-$(MHS_VERSION)/data/src/runtime

MHS_CFLAGS ?= -O3

RTS_FLAGS = \
	-I"$(MHS_RTS)" \
	-I"$(MHS_RTS)/unix" \
	-D__MHS__ \
	-pthread

RTS_SRCS = \
	"$(MHS_RTS)/main.c" \
	"$(MHS_RTS)/eval.o" \
	$(wildcard $(MHS_RTS)/eval_asm.S)

RTS_LIBS = -lm -pthread

# Validate runtime only when required.

define mhs-check-runtime
test -f "$(MHS_RTS)/mhsffi.h"
test -f "$(MHS_RTS)/main.c"
test -f "$(MHS_RTS)/eval.o"
endef

# Compile generated C.
#
# $(1): generated C file
# $(2): output object
# $(3): native headers

define mhs-compile
$(CC) $(MHS_CFLAGS) $(CPPFLAGS) $(RTS_FLAGS) \
	$(foreach h,$(3),-include "$(CURDIR)/$(h)") \
	-c "$(1)" \
	-o "$(2)"
endef

# Link MicroHs executable.
#
# $(1): object files
# $(2): output executable

define mhs-link
$(CC) $(MHS_CFLAGS) $(CPPFLAGS) $(RTS_FLAGS) \
	$(RTS_SRCS) \
	$(1) \
	$(LDFLAGS) \
	$(RTS_LIBS) $(LDLIBS) \
	-o "$(2)"
endef

# Build a MicroHs executable with native FFI.
#
# $(1): Haskell module
# $(2): output executable
# $(3): module search flags
# $(4): native headers
# $(5): native objects
# $(6): optional source directory, defaults to src

define mhs-build
$(call mhs-check-runtime)
mkdir -p "$(dir $(2))"
$(MHS) -i$(if $(strip $(6)),$(6),src) $(3) $(1) -o$(2).c
$(call mhs-compile,$(2).c,$(2).o,$(4))
$(call mhs-link,$(2).o $(5),$(2))
endef
