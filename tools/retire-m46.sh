#!/usr/bin/env bash
set -euo pipefail
test -f mk/runtime.mk
test -f tools/validate.py
test -f tools/benchmark.py
git rev-parse --verify HEAD >/dev/null
# Require each tracked file to be unchanged before removal.
files=(
  Makefile.m1
  Makefile.m2
  Makefile.m3
  Makefile.m4
  Makefile.m43
  Makefile.m452
  Makefile.m453
  Makefile.m454
  Makefile.m454p1
  Makefile.m455
  Makefile.m455a1
  Makefile.m455a1-runtime
  Makefile.m455p4
  Makefile.m4363c4c
  Makefile.m454p2
  tools/prepare-attention-a1.py
  tools/benchmark-attention-a1.py
  tools/validate-m455-a1.py
  tools/benchmark-m455-a1-runtime.sh
  tools/summarize-m455-a1-runtime.py
  tools/validate-m453.py
  tools/validate-m452.py
  tools/benchmark-m455.sh
  tools/summarize-m455.py
  tools/prepare-attention-m455.py
  tools/profile-attention-m455.sh
  tools/summarize-attention-m455.py
  tools/prepare-forward-profile.py
  tools/prepare-resource-m454.py
  app/BenchmarkAttentionProfile.hs
  app/ValidateResource.hs
  profile-src/GGUF/ForwardProfile.hs
)
for f in "${files[@]}"; do
  if [[ -e "$f" ]]; then
    git ls-files --error-unmatch "$f" >/dev/null
    git diff --quiet HEAD -- "$f" || { echo "Modified: $f"; exit 1; }
  fi
done
for f in "${files[@]}"; do
  if [[ -e "$f" ]]; then git rm -- "$f"; fi
done
