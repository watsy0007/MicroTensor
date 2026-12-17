#include "cpu_features.h"
#include "activation_q8.h"
#include "quant_q8.h"
#if defined(MT_RUNTIME_ARM) && defined(__linux__) && defined(__aarch64__)
#include <sys/auxv.h>
#include <asm/hwcap.h>
int mt_special_q8_matvec_kernel(int,const uint8_t*,int64_t,const float*,int64_t,float*,int64_t);
int mt_special_activation_matvec_kernel(int,const uint8_t*,int64_t,const int8_t*,const float*,int64_t,float*,int64_t);
static int capable(void) {
    unsigned long h=getauxval(AT_HWCAP);
    unsigned long need=HWCAP_ASIMD|HWCAP_FPHP|HWCAP_ASIMDHP|HWCAP_ASIMDDP;
    return (h&need)==need;
}
#else
static int capable(void) { return 0; }
#endif
int mt_runtime_float_backend(void) { return capable()?1:0; }
int mt_runtime_int_backend(void) { return capable()?5:0; }
int mt_runtime_float_matvec(int mode,const uint8_t*w,int64_t bytes,const float*x,int64_t n,float*y,int64_t rows) {
    if(mode==0) return mt_q8_matvec(w,bytes,x,n,y,rows);
#if defined(MT_RUNTIME_ARM) && defined(__linux__) && defined(__aarch64__)
    if(mode==1 && capable()) return mt_special_q8_matvec_kernel(4,w,bytes,x,n,y,rows);
#endif
    return -1;
}
int mt_runtime_int_matvec(int mode,const uint8_t*w,int64_t bytes,const int8_t*q,const float*d,int64_t n,float*y,int64_t rows) {
    if(mode==0) return mt_activation_matvec_kernel(0,w,bytes,q,d,n,y,rows);
#if defined(MT_RUNTIME_ARM) && defined(__linux__) && defined(__aarch64__)
    if((mode==2||mode==5) && capable()) return mt_special_activation_matvec_kernel(mode,w,bytes,q,d,n,y,rows);
#endif
    return -1;
}
