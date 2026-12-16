#include "tokenizer_compact.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <limits.h>
typedef struct { const uint8_t *p; uint32_t len; float score; int64_t id; } Entry;
typedef struct { uint8_t *data; Entry *entries; Entry **index; size_t n; } Tok;
static uint32_t word(const uint8_t *p) { return (uint32_t)p[0] | (uint32_t)p[1]<<8 | (uint32_t)p[2]<<16 | (uint32_t)p[3]<<24; }
static int cmp(const uint8_t *a,size_t na,const uint8_t *b,size_t nb) { size_t n=na<nb?na:nb; int c=n?memcmp(a,b,n):0; return c?c:(na>nb)-(na<nb); }
static int order(const void *a,const void *b) { const Entry *x=*(Entry *const *)a,*y=*(Entry *const *)b; int c=cmp(x->p,x->len,y->p,y->len); return c?c:(x->id>y->id)-(x->id<y->id); }
void mt_tok_close(void *v) { Tok *t=v; if(t){free(t->index);free(t->entries);free(t->data);free(t);} }
void *mt_tok_open(const char *path,int64_t n) {
    if(n<259 || (uint64_t)n>SIZE_MAX/sizeof(Entry) || (uint64_t)n>SIZE_MAX/sizeof(Entry *)) return NULL;
    FILE *f=fopen(path,"rb"); if(!f) return NULL;
    Tok *t=calloc(1,sizeof *t); if(!t){fclose(f);return NULL;}
    if(fseek(f,0,SEEK_END)) goto fail;
    long end=ftell(f); if(end<4 || (uint64_t)end>SIZE_MAX || (uint64_t)n>((uint64_t)end-4)/8 || fseek(f,0,SEEK_SET)) goto fail;
    size_t size=(size_t)end; t->n=(size_t)n;
    t->data=malloc(size); t->entries=malloc(t->n*sizeof *t->entries); t->index=malloc(t->n*sizeof *t->index);
    if(!t->data||!t->entries||!t->index||fread(t->data,1,size,f)!=size||fgetc(f)!=EOF||ferror(f)) goto fail;
    uint32_t mx=word(t->data); if(!mx||mx>1048576) goto fail;
    size_t off=4;
    for(size_t i=0;i<t->n;i++) {
        if(size-off<8) goto fail;
        uint32_t w=word(t->data+off),len=word(t->data+off+4); off+=8;
        if(len>mx||len>size-off||((w>>23)&255)==255) goto fail;
        float s; _Static_assert(sizeof(float)==4,"float32 required"); memcpy(&s,&w,4);
        t->entries[i]=(Entry){t->data+off,len,s,(int64_t)i}; t->index[i]=&t->entries[i]; off+=len;
    }
    if(off!=size) goto fail;
    qsort(t->index,t->n,sizeof *t->index,order); fclose(f); return t;
fail: fclose(f); mt_tok_close(t); return NULL;
}
static Entry *entry(Tok *t,int64_t i){return i>=0&&(uint64_t)i<t->n?&t->entries[i]:NULL;}
/* Match the reference balanced tree's midpoint search, including duplicates. */
static int64_t lookup(Tok *t,const uint8_t *a,size_t na,const uint8_t *b,size_t nb){
    size_t lo=0,hi=t->n;
    while(lo<hi){size_t m=lo+(hi-lo)/2; Entry *e=t->index[m]; size_t k=na<e->len?na:e->len; int c=k?memcmp(a,e->p,k):0;
        if(!c){if(na>e->len)c=1;else c=cmp(b,nb,e->p+na,e->len-na);}
        if(!c)return e->id;
        if(c<0)hi=m;else lo=m+1;
    }return -1;
}
int64_t mt_tok_find(void *v,const uint8_t *p,int64_t n){return n<0?-1:lookup(v,p,(size_t)n,NULL,0);}
int64_t mt_tok_pair(void *v,int64_t x,int64_t y){Tok *t=v;Entry *a=entry(t,x),*b=entry(t,y);return a&&b?lookup(t,a->p,a->len,b->p,b->len):-1;}
int64_t mt_tok_len(void *v,int64_t i){Entry *e=entry(v,i);return e?(int64_t)e->len:-1;}
const uint8_t *mt_tok_bytes(void *v,int64_t i){Entry *e=entry(v,i);return e?e->p:NULL;}
float mt_tok_score(void *v,int64_t i){Entry *e=entry(v,i);return e?e->score:NAN;}
