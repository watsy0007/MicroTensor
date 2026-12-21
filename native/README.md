# Native execution

Haskell owns graph construction and model execution strategy. Native entry
points implement the compute and storage operations selected by those plans.

| Files | Responsibility |
| --- | --- |
| `storage.*`, `session.*`, `kernels.*` | CPU tensor storage and compute |
| `quant_q8.*`, `activation_q8.*`, `activation_extended_*` | Weight decoding and quantized activation/matvec paths |
| `forward_ops.*` | Native transformer operators |
| `metal_plan.*`, `metal_runtime.*` | Metal command encoding, pipelines and buffers |
| `generated_kernels.h`, `generated_elementwise.h` | Generated kernel dispatch and ABI |
| `gguf_map.*`, `gguf_scan.*` | Mapped model storage and bounded metadata scanning |
| `bpe.*`, `tokenizer_compact.*`, `bpe_incremental.*` | Tokenization implementations |
| `validation.*`, `compiler_validation.h` | Numerical validation |

The directory also contains independent reference kernels, tests and profiling
helpers. The production object lists are defined in `mk/cpu.mk` and `mk/metal.mk`;
reference targets live in `mk/reference/`. Presence here does not imply use by
production inference.

Preserve exported FFI symbols and descriptor units. Tensor strides generally
use element offsets; mapped files and Metal buffer spans use bytes. Consult the
individual interface before passing offsets. Do not reorder floating-point
operations solely to shorten a kernel.
