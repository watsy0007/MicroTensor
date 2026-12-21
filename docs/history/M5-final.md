# M5 final runtime

MicroHs expresses model structure, session lifecycle and execution plans. Native CPU and Metal backends execute the plan. Metal uses persistent KV/workspace, one command buffer and one compute encoder per token for the tested models, with aligned compute copies and safe in-place operations. RMSNorm retains scratch. GGUF mapped weights are preferred; `MT_METAL_WEIGHTS=copy` forces the fallback. `MT_METAL_PROFILE=1` enables resource diagnostics. Sequential prefill remains intentional.

## Build

Docker/Nix: `make -f Makefile.runtime cpu` and `make -f Makefile.runtime metal-export`.
macOS ARM64: `make -f Makefile.runtime metal` and `make -f Makefile.runtime metal-check`.
Generation binaries: `build/generate-gguf` and `build/macos/generate-gguf`. Host generation requires pkg-config, PCRE2 and ICU as before.

## Final acceptance

Set QWEN and SMOL to the same model files in both environments. Docker: `python3 tools/final-m5.py --backend cpu`. Host: `python3 tools/final-m5.py --backend metal`. The latter requires mapped loading to actually succeed, checks copy fallback separately, and checks 11 session releases per model and mode. Device residual limits (8 MiB absolute, 1 MiB spread over eight repeated sessions) are conservative acceptance budgets, not proof of absence of leaks.

## Baseline

Run `tools/benchmark.py --backend cpu --out benches/baseline/m554/benchmark` in Docker and `MT_METAL_WEIGHTS=mapped MT_METAL_PROFILE=0 python3 tools/benchmark.py --backend metal --out benches/baseline/m554/benchmark` on host. Merge using `--backend all --summarize-only` and the same output path. Record commit, model hashes, host and OS. CPU Docker versus native Metal is not a controlled hardware comparison.

Prior M553 measurements: mapped Qwen ~70/47 tok/s (context 1/1024), Smol ~137/67. Peak RSS reduced substantially; Smol long-context throughput fell ~8% versus in-place baseline. Qwen copy regression remains unexplained. Final measurements pending. No claim of final accuracy until tests pass.
