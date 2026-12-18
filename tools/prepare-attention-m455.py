from pathlib import Path

src = Path("native/forward_ops.c").read_text()

root = Path("build/m455-attention")
root.mkdir(parents=True, exist_ok=True)

def replace_once(text, old, new):
    assert text.count(old) == 1, old
    return text.replace(old, new, 1)

profile = src

profile = replace_once(
    profile,
    '#include "forward_ops.h"',
    '''#define _POSIX_C_SOURCE 200809L
#include "forward_ops.h"
#include <stdio.h>
#include <stdlib.h>
#include <time.h>

enum {
    KV_WRITE,
    QK_DOT,
    SOFTMAX,
    AV_ACCUMULATE,
    ATTENTION_TOTAL,
    STAGE_COUNT
};

static uint64_t elapsed_ns[STAGE_COUNT];
static uint64_t stage_calls[STAGE_COUNT];
static uint64_t attention_positions;


static uint64_t now_ns(void)
{
    struct timespec ts;

    if (clock_gettime(CLOCK_MONOTONIC, &ts))
        abort();

    return (uint64_t)ts.tv_sec * UINT64_C(1000000000)
         + (uint64_t)ts.tv_nsec;
}

static void record(int stage, uint64_t start)
{
    elapsed_ns[stage] += now_ns() - start;
    stage_calls[stage]++;
}

void mt455_attention_report(void)
{
    static const char *names[] = {
        "kv_write",
        "qk_dot",
        "softmax",
        "av_accumulate",
        "attention_total"
    };

    for (int i = 0; i < STAGE_COUNT; i++)
        printf("attention_profile_%s_ns=%llu\\n",
               names[i],
               (unsigned long long)elapsed_ns[i]);

    for (int i = 0; i < STAGE_COUNT; i++)
        printf("attention_profile_%s_calls=%llu\\n",
               names[i],
               (unsigned long long)stage_calls[i]);

    printf("attention_profile_positions=%llu\\n",
           (unsigned long long)attention_positions);

    fflush(stdout);
}
'''
)

profile = replace_once(
    profile,
    'int64_t width=kv*k;',
    '''

    uint64_t total_start = now_ns();
    uint64_t stage_start = now_ns();

    attention_positions += (uint64_t)(pos + 1);

    int64_t width=kv*k;
'''
)

profile = replace_once(
    profile,
    'for(int64_t head=0;head<h;head++){',
    '''
    record(KV_WRITE, stage_start);

    for(int64_t head=0;head<h;head++){
        stage_start = now_ns();
'''
)

profile = replace_once(
    profile,
    'double total=0;',
    '''
    record(QK_DOT, stage_start);

    stage_start = now_ns();
    double total=0;
'''
)

profile = replace_once(
    profile,
    'for(int64_t j=0;j<k;j++){double sum=0;',
    '''
    record(SOFTMAX, stage_start);

    stage_start = now_ns();

    for(int64_t j=0;j<k;j++){double sum=0;
'''
)

profile = replace_once(
    profile,
    'out[head*k+j]=(float)(sum/total);}}}',
    '''
        out[head*k+j]=(float)(sum/total);
    }

    record(AV_ACCUMULATE, stage_start);
    }

    record(ATTENTION_TOTAL, total_start);
}
'''
)

(root / "forward_ops_profile.c").write_text(profile)

print("M455 ATTENTION PROFILE SOURCE: PASS")
