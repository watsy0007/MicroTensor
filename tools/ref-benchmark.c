#define _POSIX_C_SOURCE 200809L
#define main llama2_original_main
#include <stdint.h>
#include "run.c"
#undef main
#include "profile.h"
#include <limits.h>
static volatile float sink;
static int positive(const char *s) {
    char *end; long n = strtol(s, &end, 10);
    if (!*s || *end || n <= 0 || n >= INT_MAX) exit(2);
    return (int)n;
}
static double elapsed(int64_t a, int64_t b) {
    if (a < 0 || b <= a) exit(3);
    return (double)(b-a)/1e9;
}
int main(int argc, char **argv) {
    if (argc != 5) { fprintf(stderr,"usage: ref-benchmark MODEL PROMPT DECODE REPEATS\n"); return 2; }
    int p=positive(argv[2]), n=positive(argv[3]), r=positive(argv[4]);
    Transformer t;
    int64_t a=mt_now_ns();
    build_transformer(&t,argv[1]);
    int64_t b=mt_now_ns();
    if (p>t.config.seq_len || n>t.config.seq_len-p || t.config.vocab_size<=471) { free_transformer(&t); return 2; }
    printf("load_s=%.9f\n",elapsed(a,b));
    const int ids[]={1,2,471,123,456};
    for(int i=0;i<=r;i++) {
        a=mt_now_ns();
        for(int j=0;j<p;j++) sink=forward(&t,ids[j%5],j)[0];
        b=mt_now_ns();
        for(int j=p;j<p+n;j++) sink=forward(&t,ids[j%5],j)[0];
        int64_t c=mt_now_ns();
        double pre=elapsed(a,b), dec=elapsed(b,c);
        printf("trial=%d\nprefill_s=%.9f\ndecode_s=%.9f\nprefill_tok_s=%.9f\ndecode_tok_s=%.9f\n",i,pre,dec,p/pre,n/dec);
    }
    printf("peak_rss_bytes=%lld\n",(long long)mt_peak_rss_bytes());
    free_transformer(&t);
    return 0;
}
