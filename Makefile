.DEFAULT_GOAL := help
PYTHON ?= python3
.PHONY: help all cpu metal-export metal clean toolchain graph check-cpu check-metal bench-cpu bench-metal metal-check legacy smoke
help:
	@printf '%s\n' 'cpu          Build CPU generation and acceptance' 'metal-export Export Metal C and RTS in Docker/Nix' 'metal        Build exported Metal programs on macOS' 'check-cpu / check-metal  T2 runtime regression' 'test / graph  T0 compiler and plan contracts' 'smoke-cpu / smoke-metal  T1 short sequence parity' 'bench-cpu / bench-metal  Existing benchmarks' 'legacy       Historical rules: make -f mk/reference/legacy.mk TARGET' 'clean        Remove build outputs'
all: cpu
ifneq ($(filter metal check-metal bench-metal smoke-metal metal-check bench-last-metal,$(MAKECMDGOALS)),)
ifneq ($(filter cpu all check-cpu bench-cpu metal-export smoke smoke-cpu test graph bench-last-cpu,$(MAKECMDGOALS)),)
$(error Run CPU/export and Metal host builds in separate make invocations)
endif
endif
include mk/build-common.mk
include mk/cpu.mk
include mk/metal.mk
clean:
	rm -rf build
include mk/toolchain.mk
legacy:
	@echo 'Use make -f mk/reference/legacy.mk TARGET'
include mk/tests.mk
bench-cpu: cpu
	env MT_GENERATED_OPS=all $(PYTHON) tools/benchmark-runtime.py --backend cpu
bench-metal: metal
	$(PYTHON) tools/benchmark-runtime.py --backend metal

.PHONY: test-gemm bench-last-cpu bench-last-metal
test-gemm: $(CP)/test-session
	./$(CP)/test-session
	$(PYTHON) tests/test-gemm4-native.py
check-cpu: test-gemm
bench-last-cpu: cpu
bench-last-metal: metal
bench-last-cpu bench-last-metal:
	$(PYTHON) tools/benchmark-runtime.py --backend $(@:bench-last-%=%) --logits last --contexts 1 32 128 512 1024 --decode-count 64 --out benches/baseline/last/$(@:bench-last-%=%)

MNIST_DIR ?= models/mnist
.PHONY: test-mnist check-mnist
test-mnist: test-training
	$(PYTHON) tests/test-mnist.py

check-mnist: test-mnist build/train-mnist
	$(PYTHON) tools/validate-mnist.py "$(MNIST_DIR)"

.PHONY: check-training-shapes
check-training-shapes: build/train-mnist
	$(PYTHON) tools/validate-training-shapes.py "$(MNIST_DIR)"

.PHONY: check-resume
check-resume: test-training build/train-mnist
	$(PYTHON) tools/validate-resume.py "$(MNIST_DIR)"

.PHONY: inspect-training profile-training
inspect-training: build/train-mnist
	./build/train-mnist --inspect linear
	./build/train-mnist --inspect mlp

profile-training: build/train-mnist
	$(PYTHON) tools/profile-training.py "$(MNIST_DIR)"

.PHONY: compare-adam
compare-adam: build/train-mnist
	$(PYTHON) tools/compare-adam.py "$(MNIST_DIR)"

.PHONY: compare-backward-gemm
compare-backward-gemm: build/train-mnist build/train-mnist-gemm-reference
	$(PYTHON) tools/compare-adam.py "$(MNIST_DIR)" --backward-gemm

.PHONY: compare-direct-outputs
compare-direct-outputs: build/train-mnist
	$(PYTHON) tools/compare-adam.py "$(MNIST_DIR)" --direct-outputs

.PHONY: compare-multi-output
compare-multi-output: build/train-mnist
	$(PYTHON) tools/compare-adam.py "$(MNIST_DIR)" --multi-output

.PHONY: test-lm
test-lm: build/train-lm
	$(PYTHON) tests/test-lm.py

.PHONY: test-lm-export
test-lm-export: build/train-lm build/export-lm build/generate-gguf
	$(PYTHON) tests/test-lm-export.py

.PHONY: check-m14
check-m14: build/train-lm build/export-lm build/generate-gguf build/validate-runtime
	$(PYTHON) tools/accept-m14.py

.PHONY: bench-lm
bench-lm: build/train-lm
	$(PYTHON) tools/bench-lm.py
