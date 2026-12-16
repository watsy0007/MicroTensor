#include "bpe_incremental.h"
#include "tokenizer_compact.h"
#include <stdlib.h>
#include <stddef.h>
typedef struct { int64_t token; size_t prev,next,version; } Node;
typedef struct { size_t left,right,lv,rv; int64_t token; float score; } Pair;
typedef struct { void *tok; Node *nodes; Pair *heap; size_t n,used,cap; } BPE;
#define NONE SIZE_MAX
static int better(Pair a,Pair b){return a.score>b.score || (a.score==b.score && a.left<b.left);}
static int push(BPE *w,size_t l){
    if(l==NONE)return 1;
    Node *a=&w->nodes[l]; size_t r=a->next;
    if(r==NONE)return 1;
    Node *b=&w->nodes[r]; int64_t k=mt_tok_pair(w->tok,a->token,b->token);
    if(k<0)return 1;
    if(w->used==w->cap)return 0;
    Pair p={l,r,a->version,b->version,k,mt_tok_score(w->tok,k)};
    size_t i=w->used++;
    while(i){size_t parent=(i-1)/2;if(!better(p,w->heap[parent]))break;w->heap[i]=w->heap[parent];i=parent;}
    w->heap[i]=p;return 1;
}
static Pair pop(BPE *w){
    Pair top=w->heap[0],last=w->heap[--w->used];size_t i=0;
    while(i<w->used/2){size_t c=i*2+1;if(c+1<w->used&&better(w->heap[c+1],w->heap[c]))c++;if(!better(w->heap[c],last))break;w->heap[i]=w->heap[c];i=c;}
    if(w->used)w->heap[i]=last;
    return top;
}
void mt_bpe_close(void *v){BPE *w=v;if(w){free(w->nodes);free(w->heap);free(w);}}
void *mt_bpe_open(void *tok,const int64_t *ids,int64_t count){
    if(!tok||!ids||count<=0||(uint64_t)count>SIZE_MAX/sizeof(Node)||(uint64_t)count>SIZE_MAX/3/sizeof(Pair))return NULL;
    BPE *w=calloc(1,sizeof *w);if(!w)return NULL;
    w->tok=tok;w->n=(size_t)count;w->cap=3*w->n;
    w->nodes=malloc(w->n*sizeof(Node));w->heap=malloc(w->cap*sizeof(Pair));
    if(!w->nodes||!w->heap){mt_bpe_close(w);return NULL;}
    for(size_t i=0;i<w->n;i++)w->nodes[i]=(Node){ids[i],i?i-1:NONE,i+1<w->n?i+1:NONE,0};
    for(size_t i=0;i<w->n;i++)if(!push(w,i)){mt_bpe_close(w);return NULL;}
    return w;
}
int64_t mt_bpe_step(void *v){
    BPE *w=v;
    while(w->used){Pair p=pop(w);Node *a=&w->nodes[p.left],*b=&w->nodes[p.right];
        if(a->next!=p.right||a->version!=p.lv||b->version!=p.rv)continue;
        a->token=p.token;a->version++;b->version++;a->next=b->next;
        if(a->next!=NONE)w->nodes[a->next].prev=p.left;
        b->next=NONE;b->prev=NONE;
        if(!push(w,a->prev)||!push(w,p.left))return -1;
        return 1;
    }return 0;
}
int64_t mt_bpe_collect(void *v,int64_t *out){BPE *w=v;size_t n=0;for(size_t i=0;i!=NONE;i=w->nodes[i].next)out[n++]=w->nodes[i].token;return (int64_t)n;}
