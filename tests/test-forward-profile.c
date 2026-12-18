#include "forward_profile.h"
#include <assert.h>
int main(void) {
    mt_fp_reset();
    assert(mt_fp_get(0,0)==0);
    int64_t t=mt_fp_begin();
    assert(t>=0 && mt_fp_end(0,t)==0);
    assert(mt_fp_get(0,1)==1 && mt_fp_get(0,0)>=0);
    assert(mt_fp_end(15,t)==0 && mt_fp_get(15,1)==1 && mt_fp_end(16,t)==-1 && mt_fp_end(0,-1)==-1);
    assert(mt_fp_get(0,2)==-1);
    mt_fp_reset(); assert(mt_fp_get(0,1)==0);
    return 0;
}
