#include "activation_extended_q8.h"
#include "cpu_features.h"
#include <stddef.h>
#if defined(MT_RUNTIME_ARM) && defined(__linux__) && defined(__aarch64__)
#define EXT_ARM 1
int mt_dual_sdot_impl(const uint8_t*,int64_t,const int8_t*,const float*,const int8_t*,const float*,float*,int64_t);
int mt_outlier_sdot_impl(const uint8_t*,int64_t,const int8_t*,const float*,const uint8_t*,const float*,float*,int64_t);
int mt_dual_opt1_impl(const uint8_t*,int64_t,const int8_t*,const float*,const int8_t*,const float*,float*,int64_t);
int mt_dual_opt2_impl(const uint8_t*,int64_t,const int8_t*,const float*,const int8_t*,const float*,float*,int64_t);
int mt_dual_opt4_impl(const uint8_t*,int64_t,const int8_t*,const float*,const int8_t*,const float*,float*,int64_t);
int mt_outlier_branchless_impl(const uint8_t*,int64_t,const int8_t*,const float*,const uint8_t*,const float*,float*,int64_t);
#endif
int mt_extended_sdot_available(void) { return mt_runtime_int_backend()==5; }
static int valid(const uint8_t*w,int64_t bytes,const int8_t*q,const float*d,const void*extra,const float*s,int64_t n,float*y,int64_t rows) {
    if(!w||!q||!d||!extra||!s||!y||n<=0||n%32||bytes<=0||rows<=0||(uint64_t)n>SIZE_MAX/sizeof(float)||(uint64_t)bytes>SIZE_MAX||(uint64_t)rows>SIZE_MAX/sizeof(float)||n/32>INT64_MAX/34) return 0;
    int64_t rb=n/32*34; return bytes%rb==0 && bytes/rb==rows;
}
int mt_dual_sdot(const uint8_t*w,int64_t bytes,const int8_t*q,const float*d,const int8_t*q2,const float*d2,int64_t n,float*y,int64_t rows) {
    if(!valid(w,bytes,q,d,q2,d2,n,y,rows)) return -1;
#ifdef EXT_ARM
    if(mt_extended_sdot_available()) return mt_dual_sdot_impl(w,n,q,d,q2,d2,y,rows);
#endif
    return -2;
}
int mt_outlier_sdot(const uint8_t*w,int64_t bytes,const int8_t*q,const float*d,const uint8_t*idx,const float*v,int64_t n,float*y,int64_t rows) {
    if(!valid(w,bytes,q,d,idx,v,n,y,rows)) return -1;
    for(int64_t b=0;b<n/32;++b) if(idx[b]>=32 && idx[b]!=255) return -1;
#ifdef EXT_ARM
    if(mt_extended_sdot_available()) return mt_outlier_sdot_impl(w,n,q,d,idx,v,y,rows);
#endif
    return -2;
}

int mt_dual_opt1(const uint8_t*w,int64_t bytes,const int8_t*q,const float*d,const int8_t*q2,const float*d2,int64_t n,float*y,int64_t rows) {
    if(!valid(w,bytes,q,d,q2,d2,n,y,rows)) return -1;
#ifdef EXT_ARM
    if(mt_extended_sdot_available()) return mt_dual_opt1_impl(w,n,q,d,q2,d2,y,rows);
#endif
    return -2;
}

int mt_dual_opt2(const uint8_t*w,int64_t bytes,const int8_t*q,const float*d,const int8_t*q2,const float*d2,int64_t n,float*y,int64_t rows) {
    if(!valid(w,bytes,q,d,q2,d2,n,y,rows)) return -1;
#ifdef EXT_ARM
    if(mt_extended_sdot_available()) return mt_dual_opt2_impl(w,n,q,d,q2,d2,y,rows);
#endif
    return -2;
}

int mt_dual_opt4(const uint8_t*w,int64_t bytes,const int8_t*q,const float*d,const int8_t*q2,const float*d2,int64_t n,float*y,int64_t rows) {
    if(!valid(w,bytes,q,d,q2,d2,n,y,rows)) return -1;
#ifdef EXT_ARM
    if(mt_extended_sdot_available()) return mt_dual_opt4_impl(w,n,q,d,q2,d2,y,rows);
#endif
    return -2;
}

int mt_outlier_branchless(const uint8_t*w,int64_t bytes,const int8_t*q,const float*d,const uint8_t*idx,const float*v,int64_t n,float*y,int64_t rows) {
    if(!valid(w,bytes,q,d,idx,v,n,y,rows)) return -1;
    for(int64_t b=0;b<n/32;++b) if((idx[b]>=32 && idx[b]!=255) || (idx[b]==255 && v[b]!=0)) return -1;
#ifdef EXT_ARM
    if(mt_extended_sdot_available()) return mt_outlier_branchless_impl(w,n,q,d,idx,v,y,rows);
#endif
    return -2;
}
