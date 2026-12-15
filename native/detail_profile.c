#include "detail_profile.h"
#include <stdio.h>
#include <unistd.h>
#ifdef __APPLE__
#include <mach/mach.h>
#endif
static int64_t times[16], calls[16], live, peak, allocs, frees, arena_peak;
int64_t mt_prof_add(int64_t id,int64_t ns){if(id<0||id>=16||ns<0)return -1;times[id]+=ns;calls[id]++;if(id==11 && ns>arena_peak)arena_peak=ns;return 0;}
int64_t mt_prof_mem(int64_t d){if(d<0 && -d>live)return -1;live+=d;if(live>peak)peak=live;if(d>0)allocs++;if(d<0)frees++;return 0;}
int64_t mt_prof_reset(void){for(int i=0;i<16;i++)times[i]=calls[i]=0;peak=live;allocs=frees=arena_peak=0;return 0;}
int64_t mt_prof_get(int64_t id,int64_t field){if(id>=0&&id<16)return field==0?times[id]:calls[id];switch(id){case 16:return live;case 17:return peak;case 18:return allocs;case 19:return frees;case 20:return arena_peak;default:return -1;}}
int64_t mt_prof_rss(void){
#ifdef __linux__
 FILE *f=fopen("/proc/self/statm","r"); long total,rss; if(!f)return -1;int n=fscanf(f,"%ld %ld",&total,&rss);fclose(f);return n==2?(int64_t)rss*sysconf(_SC_PAGESIZE):-1;
#elif defined(__APPLE__)
 mach_task_basic_info_data_t info;mach_msg_type_number_t n=MACH_TASK_BASIC_INFO_COUNT;return task_info(mach_task_self(),MACH_TASK_BASIC_INFO,(task_info_t)&info,&n)==KERN_SUCCESS?(int64_t)info.resident_size:-1;
#else
 return -1;
#endif
}

