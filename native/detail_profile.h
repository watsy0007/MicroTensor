#ifndef MT_DETAIL_PROFILE_H
#define MT_DETAIL_PROFILE_H
#include <stdint.h>
int64_t mt_prof_add(int64_t id,int64_t ns);
int64_t mt_prof_get(int64_t id,int64_t field);
int64_t mt_prof_reset(void);
int64_t mt_prof_mem(int64_t delta);
int64_t mt_prof_rss(void);
#endif

