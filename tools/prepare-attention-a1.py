from pathlib import Path

src = Path("native/forward_ops.c").read_text()

root = Path("build/m455-a1")
root.mkdir(parents=True, exist_ok=True)

anchor = "void mt_fw_attend("

assert src.count(anchor) == 1

# Preserve the complete original attention implementation.
reference = src[src.index(anchor):].strip()

assert reference.endswith("}")
assert reference.count("void mt_fw_attend(") == 1

old = (
    "for(int64_t j=0;j<k;j++){"
    "double sum=0;"
    "for(int64_t t=0;t<=pos;t++)"
    "sum+=(double)scores[t]*vc[t*width+base+j];"
    "out[head*k+j]=(float)(sum/total);"
    "}"
)

new = """
        double acc[k];

        for (int64_t j = 0; j < k; j++)
            acc[j] = 0;

        for (int64_t t = 0; t <= pos; t++) {
            const float *row = vc + t * width + base;
            const double score = scores[t];

            for (int64_t j = 0; j < k; j++)
                acc[j] += score * row[j];
        }

        for (int64_t j = 0; j < k; j++)
            out[head*k+j] = (float)(acc[j] / total);
"""

assert reference.count(old) == 1, (
    "AV reference source changed"
)

a0 = reference.replace(
    "mt_fw_attend(", "mt_attend_a0(", 1
)

a1 = reference.replace(old, new, 1).replace(
    "mt_fw_attend(", "mt_attend_a1(", 1
)

header = """#include <stdint.h>
#include <math.h>
#include <string.h>

"""

(root / "attention_a0.c").write_text(
    header + a0 + "\n"
)

(root / "attention_a1.c").write_text(
    header + a1 + "\n"
)

# Candidate production source, not installed.
(root / "forward_ops_a1.c").write_text(
    src.replace(old, new, 1)
)

print("M455 A0/A1 SOURCE: PASS")
