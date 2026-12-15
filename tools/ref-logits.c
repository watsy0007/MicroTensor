#define main llama2_original_main
#include "run.c"
#undef main
int main(int argc, char **argv) {
    if (argc < 3) return 1;
    Transformer t;
    build_transformer(&t, argv[1]);
    for (int pos=0; pos<argc-2; pos++) {
        int token=atoi(argv[pos+2]);
        if(token<0 || token>=t.config.vocab_size || pos>=t.config.seq_len) {free_transformer(&t); return 2;}
        float *logits=forward(&t,token,pos);
        for(int i=0;i<t.config.vocab_size;i++) printf("%d\t%d\t%.9g\n",pos,i,logits[i]);
    }
    free_transformer(&t); return 0;
}
