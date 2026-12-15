include Makefile.m2

.DEFAULT_GOAL := test-m3

# ============================================================
# Native object and header groups
# ============================================================

M30_RSS := build/m30-rss.o

M30_OBJS := \
	$(M2_PROFILE_OBJECTS) \
	$(M30_RSS)

M30_HEADERS := \
	$(M2_PROFILE_HEADERS) \
	native/rss_m30.h

M3_TEST_TIMEOUT ?= 60

.PHONY: \
	test-m3 \
	runtime-stages \
	test-lifecycle-m3

# ============================================================
# M3 full regression
# ============================================================

test-m3: test-lifecycle-m3

# ============================================================
# Native RSS measurement
# ============================================================

build/m30-rss.o: native/rss_m30.c native/rss_m30.h
	mkdir -p $(@D)
	$(CC) -std=c99 -O3 -Wall -Wextra -Werror -c $< -o $@

# ============================================================
# M3.0: Runtime stages
# ============================================================

runtime-stages: $(M30_OBJS)
	$(call mhs-build,RuntimeStages,build/runtime-stages,-iapp,$(M30_HEADERS),$(M30_OBJS))

# ============================================================
# M3: Runtime lifecycle correctness
# ============================================================

test-lifecycle-m3: $(M24_OBJECTS)
	$(PYTHON) tools/fixture-m25.py
	$(call mhs-build,TestLifecycleM3,build/test-lifecycle-m3,-itests,$(M24_HEADERS),$(M24_OBJECTS))
	timeout $(M3_TEST_TIMEOUT) ./build/test-lifecycle-m3

