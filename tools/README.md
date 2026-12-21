# Validation and experiment tools

Run scripts from the repository root. Prefer the root Makefile for current
acceptance; historical scripts may require reference targets or old fixtures.

| Entry point | Purpose |
| --- | --- |
| `validate-runtime.py` | Current smoke/full runtime acceptance |
| `validate-logits.py`, `validate-sequence.py` | Runtime correctness checks |
| `benchmark-runtime.py` | Current CPU/Metal benchmark |
| `validate-layer-prefill.py`, `validate-metal-chunk.py` | Prefill-specific checks |
| `sync-metal-runtime.py` | Metal export support |
| `metal_*_test.c` | Independent native Metal checks |

Numbered scripts (for example `test-m431.py`, `retest-m714.py`) preserve
historical experiment entry points. They are not a new public API. Keep their
paths stable because reference Makefiles and old reports may invoke them.
Do not infer that every unnumbered script is part of production acceptance.
See `mk/reference/` and `docs/history/` for historical context.
