#include "metal_runtime.m"
#include "metal_plan.h"
#include <math.h>
#include <time.h>
/* One SIMD group per matrix row; Q8_0 is decoded inside the dot product. */
static NSString *const mv_source = @"#include <metal_stdlib>\nusing namespace metal;\nstruct Q8 { half d; char q[32]; };\nkernel void mv1(device const float* w [[buffer(0)]], device const float* x [[buffer(1)]], device float* y [[buffer(2)]], constant uint& n [[buffer(3)]], uint r [[threadgroup_position_in_grid]], uint lane [[thread_index_in_simdgroup]], uint width [[threads_per_simdgroup]]) { float s=0; for(uint j=lane;j<n;j+=width) s=fma(w[ulong(r)*n+j],x[j],s); s=simd_sum(s); if(lane==0)y[r]=s; }\nkernel void mvhalf(device const half* w [[buffer(0)]], device const float* x [[buffer(1)]], device float* y [[buffer(2)]], constant uint& n [[buffer(3)]], uint r [[threadgroup_position_in_grid]], uint lane [[thread_index_in_simdgroup]], uint width [[threads_per_simdgroup]]) { float s=0; for(uint j=lane;j<n;j+=width) s=fma(float(w[ulong(r)*n+j]),x[j],s); s=simd_sum(s); if(lane==0)y[r]=s; }\nkernel void mvq8(device const Q8* w [[buffer(0)]], device const float* x [[buffer(1)]], device float* y [[buffer(2)]], constant uint& n [[buffer(3)]], uint r [[threadgroup_position_in_grid]], uint lane [[thread_index_in_simdgroup]], uint width [[threads_per_simdgroup]]) { float s=0; for(uint j=lane;j<n;j+=width) { device const Q8& b=w[ulong(r)*(n/32)+j/32]; s=fma(float(b.d)*float(b.q[j%32]),x[j],s); } s=simd_sum(s); if(lane==0)y[r]=s; }\n";
static NSString *const ops_source = @"#include <metal_stdlib>\nusing namespace metal;\n"
"kernel void rms(device const float*x [[buffer(0)]],device const float*a [[buffer(1)]],device float*y [[buffer(2)]],constant uint&n [[buffer(3)]],constant uint&pos [[buffer(4)]],constant float&eps [[buffer(5)]],uint r [[threadgroup_position_in_grid]],uint l [[thread_index_in_simdgroup]],uint w [[threads_per_simdgroup]]){float s=0;for(uint j=l;j<n;j+=w){float v=x[ulong(r)*n+j];s=fma(v,v,s);}float k=rsqrt(simd_sum(s)/float(n)+eps);for(uint j=l;j<n;j+=w)y[ulong(r)*n+j]=x[ulong(r)*n+j]*k*a[j];}\n"
"kernel void rope(device const float*x [[buffer(0)]],device const float*a [[buffer(1)]],device float*y [[buffer(2)]],constant uint&n [[buffer(3)]],constant uint&pos [[buffer(4)]],constant float&base [[buffer(5)]],uint i [[thread_position_in_grid]]){uint h=n/2;uint j=i%h;bool inter=base<0;ulong k=ulong(i/h)*n+(inter?2*j:j);uint delta=inter?1:h;float t=float(pos)*pow(abs(base),-2.0f*float(j)/float(n));float c=cos(t),s=sin(t);float u=x[k],v=x[k+delta];y[k]=u*c-v*s;y[k+delta]=u*s+v*c;}\n"
"kernel void silu(device const float*x [[buffer(0)]],device const float*a [[buffer(1)]],device float*y [[buffer(2)]],uint i [[thread_position_in_grid]]){y[i]=(x[i]/(1.0f+exp(-x[i])))*a[i];}\n"
"kernel void residual(device const float*x [[buffer(0)]],device const float*a [[buffer(1)]],device float*y [[buffer(2)]],uint i [[thread_position_in_grid]]){y[i]=x[i]+a[i];}\n";
/* GQA cache layout: [token, kvHead, feature]; scores: [queryHead, token].
 * The uint4 parameters are query heads, KV heads, head dimension, prefix length. */
static NSString *const att_source = @"#include <metal_stdlib>\nusing namespace metal;\n"
"kernel void score(device const float*q [[buffer(0)]],device const float*k [[buffer(1)]],device float*s [[buffer(2)]],constant uint4&a [[buffer(3)]],uint2 g [[threadgroup_position_in_grid]],uint l [[thread_index_in_simdgroup]],uint w [[threads_per_simdgroup]]){uint t=g.x,h=g.y,kh=h/(a.x/a.y);float z=0;for(uint j=l;j<a.z;j+=w)z=fma(q[ulong(h)*a.z+j],k[(ulong(t)*a.y+kh)*a.z+j],z);z=simd_sum(z);if(l==0)s[ulong(h)*a.w+t]=z*rsqrt(float(a.z));}\n"
"kernel void softmax(device float*s [[buffer(0)]],constant uint4&a [[buffer(1)]],uint h [[threadgroup_position_in_grid]],uint l [[thread_index_in_simdgroup]],uint w [[threads_per_simdgroup]]){device float*p=s+ulong(h)*a.w;float m=-INFINITY;for(uint t=l;t<a.w;t+=w)m=max(m,p[t]);m=simd_max(m);float z=0;for(uint t=l;t<a.w;t+=w)z+=exp(p[t]-m);z=simd_sum(z);simdgroup_barrier(mem_flags::mem_device);for(uint t=l;t<a.w;t+=w)p[t]=exp(p[t]-m)/z;}\n"
"kernel void value(device const float*s [[buffer(0)]],device const float*v [[buffer(1)]],device float*y [[buffer(2)]],constant uint4&a [[buffer(3)]],uint2 g [[thread_position_in_grid]]){uint j=g.x,h=g.y,kh=h/(a.x/a.y);float z=0;for(uint t=0;t<a.w;++t)z=fma(s[ulong(h)*a.w+t],v[(ulong(t)*a.y+kh)*a.z+j],z);y[ulong(h)*a.z+j]=z;}\n"
#ifdef MT_METAL_PARALLEL_AV
"kernel void value_parallel(device const float*s [[buffer(0)]],device const float*v [[buffer(1)]],device float*y [[buffer(2)]],constant uint4&a [[buffer(3)]],uint2 g [[threadgroup_position_in_grid]],uint l [[thread_index_in_simdgroup]]){uint j=g.x*8+l%8,h=g.y,kh=h/(a.x/a.y);float z=0;if(j<a.z)for(ulong t=l/8;t<a.w;t+=4)z=fma(s[ulong(h)*a.w+t],v[(t*a.y+kh)*a.z+j],z);z+=simd_shuffle_down(z,ushort(16));z+=simd_shuffle_down(z,ushort(8));if(l<8&&j<a.z)y[ulong(h)*a.z+j]=z;}\n"
#endif
;

static NSString *const copy_source = @"#include <metal_stdlib>\nusing namespace metal;\nkernel void copy_words(device const uint* x [[buffer(0)]], device uint* y [[buffer(1)]], uint i [[thread_position_in_grid]]) { y[i]=x[i]; }\n";

struct MTMetalPlan { int tile4[2]; MTMetal *ctx; void *pipelines; void *command; void *encoder; int failed; unsigned long long tokens, computes, blits; double gpu_seconds; unsigned long long dispatches, barriers, encode_ns, wait_ns, started_ns; };
static id<MTLBuffer> obj(MTMetalBuffer *b) { return b ? (__bridge id<MTLBuffer>)b->object : nil; }
#ifdef MT_METAL_PARALLEL_AV
enum { COPY_PIPELINE=11, FIRST_GENERATED=12 };
#else
enum { COPY_PIPELINE=10, FIRST_GENERATED=11 };
#endif
static int fail(MTMetalPlan *p) { if(p) p->failed=1; return -1; }
static int valid(MTMetalPlan *p, MTMetalBuffer *b, size_t n) { return p && b && b->bytes>=n && obj(b).device==(__bridge id)p->ctx->device; }
MTMetalPlan *mt_plan_create(MTMetal *c) {
 if(!c)return NULL;
 @autoreleasepool {
 id<MTLDevice>d=(__bridge id)c->device; NSMutableArray *ps=[NSMutableArray array];
 NSArray *sources=@[mv_source,ops_source,att_source,copy_source];
 NSArray *names=@[@[@"mv1",@"mvhalf",@"mvq8"],@[@"rms",@"rope",@"silu",@"residual"],@[@"score",@"softmax",@"value"
#ifdef MT_METAL_PARALLEL_AV
 ,@"value_parallel"
#endif
 ],@[@"copy_words"]];
 for(unsigned i=0;i<4;i++){NSError *err=nil;id<MTLLibrary>lib=[d newLibraryWithSource:sources[i] options:nil error:&err];if(!lib){NSLog(@"%@",err);return NULL;}for(NSString *name in names[i]){id<MTLFunction>f=[lib newFunctionWithName:name];if(!f)return NULL;id<MTLComputePipelineState>v=[d newComputePipelineStateWithFunction:f error:&err];if(!v){NSLog(@"%@",err);return NULL;}[ps addObject:v];}}
 MTMetalPlan*p=calloc(1,sizeof *p);if(!p)return NULL;p->ctx=c;p->pipelines=(__bridge_retained void*)ps;return p;
 }}
static void close_compute(MTMetalPlan*p){if(p && p->encoder){id<MTLComputeCommandEncoder> e=CFBridgingRelease(p->encoder);p->encoder=NULL;[e endEncoding];}}
void mt_plan_abort(MTMetalPlan*p){close_compute(p);if(p&&p->command){(void)CFBridgingRelease(p->command);p->command=NULL;}if(p)p->failed=0;}
void mt_plan_free(MTMetalPlan*p){if(p){if(p->ctx->profile) fprintf(stderr,"metal_plan tokens=%llu compute_encoders=%llu blit_encoders=%llu gpu_seconds=%.9f\n",p->tokens,p->computes,p->blits,p->gpu_seconds);mt_plan_abort(p);(void)CFBridgingRelease(p->pipelines);free(p);}}
int mt_plan_begin(MTMetalPlan*p){if(!p||p->command)return -1;uint64_t started=p->ctx->profile?clock_gettime_nsec_np(CLOCK_UPTIME_RAW):0;if(p->ctx->profile && !p->tokens) fprintf(stderr,"metal_ready live_bytes=%zu live_buffers=%zu device_bytes=%llu\n",p->ctx->live,p->ctx->count,(unsigned long long)[(__bridge id<MTLDevice>)p->ctx->device currentAllocatedSize]);@autoreleasepool{id<MTLCommandQueue>q=(__bridge id)p->ctx->queue;id<MTLCommandBuffer>cmd=[q commandBuffer];if(!cmd)return -1;p->command=(__bridge_retained void*)cmd;p->failed=0;if(p->ctx->profile)p->started_ns=started;return 0;}}
int mt_plan_end(MTMetalPlan*p){if(!p||!p->command)return -1;if(p->failed){mt_plan_abort(p);return -1;}@autoreleasepool{id<MTLCommandBuffer>cmd=(__bridge id)p->command;close_compute(p);uint64_t submitted=p->ctx->profile?clock_gettime_nsec_np(CLOCK_UPTIME_RAW):0;[cmd commit];[cmd waitUntilCompleted];int rc=cmd.status==MTLCommandBufferStatusCompleted?0:-1;if(!rc && p->ctx->profile){p->tokens++;p->encode_ns+=submitted-p->started_ns;p->wait_ns+=clock_gettime_nsec_np(CLOCK_UPTIME_RAW)-submitted;p->gpu_seconds+=cmd.GPUEndTime-cmd.GPUStartTime;}if(rc)NSLog(@"%@",cmd.error);mt_plan_abort(p);return rc;}}
static id<MTLComputeCommandEncoder> enc(MTMetalPlan*p,unsigned i, MTLSize *g){if(!p||!p->command||p->failed)return nil;NSArray*ps=(__bridge id)p->pipelines;id<MTLComputePipelineState>s=ps[i];id<MTLCommandBuffer>cmd=(__bridge id)p->command;id<MTLComputeCommandEncoder>e=(__bridge id)p->encoder;if(e){[e memoryBarrierWithScope:MTLBarrierScopeBuffers];if(p->ctx->profile)p->barriers++;}else{e=[cmd computeCommandEncoder];if(e){p->encoder=(__bridge_retained void*)e;if(p->ctx->profile)p->computes++;}}if(e){if(p->ctx->profile)p->dispatches++;[e setComputePipelineState:s];*g=MTLSizeMake(s.threadExecutionWidth,1,1);}return e;}
int mt_plan_matvec(MTMetalPlan*p,MTMetalBuffer*w,MTMetalBuffer*x,MTMetalBuffer*y,unsigned m,unsigned n,unsigned v){return mt_plan_matvec_at(p,w,0,x,y,m,n,v);}
int mt_plan_matvec_at(MTMetalPlan*p,MTMetalBuffer*w,size_t start,MTMetalBuffer*x,MTMetalBuffer*y,unsigned m,unsigned n,unsigned v){
 if(!m||!n||v>2||(v==2&&n%32)||w==y||x==y)return fail(p);size_t row=v==2?(size_t)(n/32)*34:(size_t)n*(v==1?2:4);if(m>SIZE_MAX/row||start%4||start>SIZE_MAX-m*row||!valid(p,w,start+m*row)||!valid(p,x,(size_t)n*4)||!valid(p,y,(size_t)m*4))return fail(p);
 @autoreleasepool{MTLSize g;id<MTLComputeCommandEncoder>e=enc(p,v,&g);if(!e)return fail(p);[e setBuffer:obj(w) offset:start atIndex:0];[e setBuffer:obj(x) offset:0 atIndex:1];[e setBuffer:obj(y) offset:0 atIndex:2];[e setBytes:&n length:4 atIndex:3];[e dispatchThreadgroups:MTLSizeMake(m,1,1) threadsPerThreadgroup:g];return 0;}}
int mt_plan_op(MTMetalPlan*p,unsigned op,MTMetalBuffer*x,MTMetalBuffer*a,MTMetalBuffer*y,unsigned rows,unsigned cols,unsigned pos,float param){size_t n=(size_t)rows*cols;if(op>4||!rows||!cols||n>UINT32_MAX||(op==0&&(x==y||a==y))||!valid(p,x,n*4)||!valid(p,y,n*4)||(op!=1&&op!=4&&!valid(p,a,(op==0?cols:n)*4))||((op<=1||op==4)&&(!isfinite(param)||param<=0))||((op==1||op==4)&&cols%2))return fail(p);
 if(op==4){op=1;param=-param;}
 @autoreleasepool{MTLSize g;id<MTLComputeCommandEncoder>e=enc(p,3+op,&g);if(!e)return fail(p);[e setBuffer:obj(x) offset:0 atIndex:0];[e setBuffer:obj(op==1?x:a) offset:0 atIndex:1];[e setBuffer:obj(y) offset:0 atIndex:2];if(op<=1){[e setBytes:&cols length:4 atIndex:3];[e setBytes:&pos length:4 atIndex:4];[e setBytes:&param length:4 atIndex:5];}if(op==0)[e dispatchThreadgroups:MTLSizeMake(rows,1,1) threadsPerThreadgroup:g];else [e dispatchThreads:MTLSizeMake(op==1?n/2:n,1,1) threadsPerThreadgroup:g];return 0;}}
int mt_plan_copy(MTMetalPlan*p,MTMetalBuffer*src,MTMetalBuffer*dst,size_t offset,size_t n){return mt_plan_copy_at(p,src,0,dst,offset,n);}
int mt_plan_copy_at(MTMetalPlan*p,MTMetalBuffer*src,size_t start,MTMetalBuffer*dst,size_t offset,size_t n){if(!p||!p->command||p->failed||!n||offset>SIZE_MAX-n||src==dst||start>SIZE_MAX-n||!valid(p,src,start+n)||!valid(p,dst,offset+n))return fail(p);@autoreleasepool{if((start%4)==0 && (offset%4)==0 && (n%4)==0 && n/4<=UINT32_MAX){MTLSize g;id<MTLComputeCommandEncoder>e=enc(p,COPY_PIPELINE,&g);if(!e)return fail(p);[e setBuffer:obj(src) offset:start atIndex:0];[e setBuffer:obj(dst) offset:offset atIndex:1];[e dispatchThreads:MTLSizeMake(n/4,1,1) threadsPerThreadgroup:g];return 0;}close_compute(p);id<MTLCommandBuffer>cmd=(__bridge id)p->command;id<MTLBlitCommandEncoder>e=[cmd blitCommandEncoder];if(!e)return fail(p);if(p->ctx->profile)p->blits++;[e copyFromBuffer:obj(src) sourceOffset:start toBuffer:obj(dst) destinationOffset:offset size:n];[e endEncoding];return 0;}}
int mt_plan_attention(MTMetalPlan*p,MTMetalBuffer*q,MTMetalBuffer*k,MTMetalBuffer*v,MTMetalBuffer*s,MTMetalBuffer*y,unsigned h,unsigned kh,unsigned d,unsigned len){if(!h||!kh||!d||!len||h%kh||(size_t)len>SIZE_MAX/4/kh/d||(size_t)h>SIZE_MAX/4/len||(size_t)h>SIZE_MAX/4/d)return fail(p);size_t kv=(size_t)len*kh*d*4,qd=(size_t)h*d*4;if(!valid(p,q,qd)||!valid(p,k,kv)||!valid(p,v,kv)||!valid(p,s,(size_t)h*len*4)||!valid(p,y,qd)||s==q||s==k||s==v||s==y||y==q||y==k||y==v)return fail(p);
 @autoreleasepool{unsigned a[]={h,kh,d,len};for(unsigned stage=0;stage<3;stage++){MTLSize g;unsigned pipeline=7+stage;
#ifdef MT_METAL_PARALLEL_AV
 if(stage==2 && len>=128){NSArray *ps=(__bridge NSArray*)p->pipelines;id<MTLComputePipelineState> av=ps[10];if(av.threadExecutionWidth==32 && av.maxTotalThreadsPerThreadgroup>=32)pipeline=10;}
#endif
 id<MTLComputeCommandEncoder>e=enc(p,pipeline,&g);if(!e)return fail(p);if(stage==0){[e setBuffer:obj(q) offset:0 atIndex:0];[e setBuffer:obj(k) offset:0 atIndex:1];[e setBuffer:obj(s) offset:0 atIndex:2];[e setBytes:a length:sizeof a atIndex:3];[e dispatchThreadgroups:MTLSizeMake(len,h,1) threadsPerThreadgroup:g];}else if(stage==1){[e setBuffer:obj(s) offset:0 atIndex:0];[e setBytes:a length:sizeof a atIndex:1];[e dispatchThreadgroups:MTLSizeMake(h,1,1) threadsPerThreadgroup:g];}else{[e setBuffer:obj(s) offset:0 atIndex:0];[e setBuffer:obj(v) offset:0 atIndex:1];[e setBuffer:obj(y) offset:0 atIndex:2];[e setBytes:a length:sizeof a atIndex:3];if(pipeline==10)[e dispatchThreadgroups:MTLSizeMake((d-1)/8+1,h,1) threadsPerThreadgroup:g];else [e dispatchThreads:MTLSizeMake(d,h,1) threadsPerThreadgroup:g];}}return 0;}}

int mt_plan_register(MTMetalPlan *p, const char *source, const char *name) {
 if(!p || p->command || !source || !name) return -1;
 @autoreleasepool {
  id<MTLDevice>d=(__bridge id)p->ctx->device;
  MTLCompileOptions *opts=[MTLCompileOptions new];
  opts.mathMode = MTLMathModeSafe;
  opts.mathFloatingPointFunctions = MTLMathFloatingPointFunctionsPrecise;
  NSError *err=nil;
  id<MTLLibrary>lib=[d newLibraryWithSource:[NSString stringWithUTF8String:source] options:opts error:&err];
  if(!lib){NSLog(@"%@",err);return -1;}
  id<MTLFunction>f=[lib newFunctionWithName:[NSString stringWithUTF8String:name]];
  if(!f)return -1;
  id<MTLComputePipelineState>s=[d newComputePipelineStateWithFunction:f error:&err];
  if(!s){NSLog(@"%@",err);return -1;}
  NSMutableArray *ps=(__bridge id)p->pipelines;
  int i=(int)ps.count; [ps addObject:s]; return i;
 }
}
static int generated_dispatch(MTMetalPlan *p,unsigned pipeline,MTMetalBuffer *out,MTMetalBuffer **inputs,const size_t *offsets,const size_t *spans,unsigned count,unsigned n,int reduction,size_t output_count){
 if(!p||!p->command||p->failed||pipeline<FIRST_GENERATED||pipeline>=[(__bridge NSArray*)p->pipelines count]||!n||!count||count>29||!inputs||!offsets||!spans||!output_count||output_count>UINT32_MAX||!valid(p,out,output_count*4))return fail(p);
 for(unsigned j=0;j<count;j++)if(inputs[j]==out||offsets[j]%4||!spans[j]||offsets[j]>SIZE_MAX-spans[j]||!valid(p,inputs[j],offsets[j]+spans[j]))return fail(p);
 @autoreleasepool{MTLSize g;id<MTLComputeCommandEncoder>e=enc(p,pipeline,&g);if(!e)return fail(p);
 [e setBuffer:obj(out) offset:0 atIndex:0];
 for(unsigned j=0;j<count;j++)[e setBuffer:obj(inputs[j]) offset:offsets[j] atIndex:j+1];
 [e setBytes:&n length:4 atIndex:count+1];if(reduction) [e dispatchThreadgroups:MTLSizeMake(n,1,1) threadsPerThreadgroup:g]; else [e dispatchThreads:MTLSizeMake(n,1,1) threadsPerThreadgroup:g];return 0;}
}

int mt_plan_generated(MTMetalPlan*p,unsigned id,MTMetalBuffer*out,MTMetalBuffer**inputs,const size_t*offsets,const size_t*spans,unsigned count,unsigned n){return generated_dispatch(p,id,out,inputs,offsets,spans,count,n,0,n);}
int mt_plan_generated_reduce(MTMetalPlan*p,unsigned id,MTMetalBuffer*out,MTMetalBuffer**inputs,const size_t*offsets,const size_t*spans,unsigned count,unsigned n){return generated_dispatch(p,id,out,inputs,offsets,spans,count,n,1,n);}

int mt_plan_generated_rows(MTMetalPlan*p,unsigned id,MTMetalBuffer*out,MTMetalBuffer**inputs,const size_t*offsets,const size_t*spans,unsigned count,unsigned rows,unsigned cols){if(!cols||!rows||rows>UINT32_MAX/cols)return fail(p);return generated_dispatch(p,id,out,inputs,offsets,spans,count,rows,1,(size_t)rows*cols);}

/* Cumulative counters, read only between completed tokens. */
int64_t mt_plan_profile(MTMetalPlan *p, unsigned field) {
    if (!p || !p->ctx->profile || p->command) return -1;
    switch(field) {
    case 0: return p->tokens;
    case 1: return p->computes;
    case 2: return p->blits;
    case 3: return p->dispatches;
    case 4: return p->barriers;
    case 5: return p->encode_ns;
    case 6: return p->wait_ns;
    case 7: return (int64_t)(p->gpu_seconds * 1e9);
    default: return -1;
    }
}

#ifdef MT_PROJECTION_SOURCE
int mt_plan_enable_ffn(MTMetalPlan *p) {
    if(!p || p->command) return -1;
    @autoreleasepool {
        id<MTLDevice> dev=(__bridge id)p->ctx->device;
        NSMutableArray *ps=(__bridge id)p->pipelines;
        for(int q=0;q<2;q++) {
            if(p->tile4[q]) continue;
            NSString *src=[NSString stringWithFormat:@"#define Q8 %d\n#define TILE 4\n%s",q,MT_PROJECTION_SOURCE];
            NSError *err=nil;
            id<MTLLibrary> lib=[dev newLibraryWithSource:src options:nil error:&err];
            if(!lib) { NSLog(@"%@",err); return -1; }
            id<MTLFunction> fn=[lib newFunctionWithName:@"project"];
            if(!fn) return -1;
            id<MTLComputePipelineState> pipeline=[dev newComputePipelineStateWithFunction:fn error:&err];
            if(!pipeline) { NSLog(@"%@",err); return -1; }
            p->tile4[q]=(int)ps.count;
            [ps addObject:pipeline];
        }
    }
    return 0;
}

int mt_plan_project8(MTMetalPlan *p, MTMetalBuffer *w, size_t start,
                     MTMetalBuffer *x, MTMetalBuffer *y, unsigned n, unsigned k, unsigned v) {
    if(!p || !n || !k || (v!=0 && v!=2) || (v==2 && k%32) ||
       start%4 || x==y || w==y || !p->tile4[v/2]) return fail(p);
    size_t row=v==2 ? (size_t)(k/32)*34 : (size_t)k*4;
    if(n>(SIZE_MAX-start)/row || !valid(p,w,start+n*row) ||
       !valid(p,x,(size_t)32*k) || !valid(p,y,(size_t)32*n)) return fail(p);
    @autoreleasepool {
        MTLSize group;
        id<MTLComputeCommandEncoder> e=enc(p,p->tile4[v/2],&group);
        if(!e) return fail(p);
        unsigned shape[]={8,k,n,0};
        [e setBuffer:obj(w) offset:start atIndex:0];
        [e setBuffer:obj(x) offset:0 atIndex:1];
        [e setBuffer:obj(y) offset:0 atIndex:2];
        [e setBytes:shape length:sizeof(shape) atIndex:3];
        [e dispatchThreadgroups:MTLSizeMake(n,2,1) threadsPerThreadgroup:group];
        return 0;
    }
}
#endif
