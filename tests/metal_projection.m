// Standalone fixture. Access the existing plan encoder without changing its ABI.
#include "metal_plan.m"
#define CHECK(c) do { if(!(c)){fprintf(stderr,"FAIL %d %s\n",__LINE__,#c);exit(1);} } while(0)
enum { REPS=16, RUNS=9 };
static unsigned addPipeline(MTMetalPlan *p,int q8,int tile) {
    NSError *err=nil;
    NSString *body=[NSString stringWithContentsOfFile:@"native/projection.metal"
                        encoding:NSUTF8StringEncoding error:&err];
    if(!body) NSLog(@"%@",err);
    CHECK(body);
    NSString *source=[NSString stringWithFormat:@"#define Q8 %d\n#define TILE %d\n%@",q8,tile,body];
    id<MTLDevice> dev=(__bridge id)p->ctx->device;
    // Match mv_source compile options, including the math mode.
    id<MTLLibrary> lib=[dev newLibraryWithSource:source options:nil error:&err];
    if(!lib) NSLog(@"%@",err);
    CHECK(lib);
    id<MTLFunction> f=[lib newFunctionWithName:@"project"];
    CHECK(f);
    id<MTLComputePipelineState> pipeline=[dev newComputePipelineStateWithFunction:f error:&err];
    if(!pipeline) NSLog(@"%@",err);
    CHECK(pipeline);
    NSMutableArray *ps=(__bridge id)p->pipelines;
    [ps addObject:pipeline];
    return (unsigned)ps.count-1;
}
static unsigned seed=853;
static unsigned randomWord(void) { seed=1664525u*seed+1013904223u;return seed>>8; }
static float sampleValue(void) {return ((int)randomWord()-8388608)/8388608.f;}
static double median(double *a) {
    for(int i=1;i<RUNS;i++) for(int j=i;j && a[j]<a[j-1];j--) {
        double x=a[j];a[j]=a[j-1];a[j-1]=x;
    }
    return a[RUNS/2];
}
static void run(MTMetalPlan *p,int q8,unsigned *ids,unsigned m,unsigned k,unsigned n) {
    const size_t bytes=q8?n*(k/32)*34:n*k*4;
    CHECK(m && n && k && (!q8 || k%32==0));
    MTMetalBuffer *w=mt_metal_buffer_alloc(p->ctx,bytes);
    MTMetalBuffer *x=mt_metal_buffer_alloc(p->ctx,m*k*4);
    MTMetalBuffer *y[3];
    CHECK(w && x);
    for(int a=0;a<3;a++) {
        y[a]=mt_metal_buffer_alloc(p->ctx,(m*n+4)*4);
        CHECK(y[a]);
        memset(mt_metal_buffer_data(y[a]),255,(m*n+4)*4);
    }
    uint8_t *raw=mt_metal_buffer_data(w);
    if(q8) for(size_t i=0;i<bytes;i+=34) {
        unsigned h=0x1800+randomWord()%0xc00;
        raw[i]=h&255;raw[i+1]=h>>8;
        for(int j=2;j<34;j++) raw[i+j]=randomWord()&255;
    } else for(unsigned i=0;i<n*k;i++) ((float*)raw)[i]=sampleValue();
    float *input=mt_metal_buffer_data(x);
    for(unsigned i=0;i<m*k;i++) input[i]=sampleValue();
    unsigned shape[4]={m,k,n,0};
    double gpu[3][RUNS],wall[3][RUNS];
    for(int r=-1;r<RUNS;r++) for(int j=0;j<3;j++) @autoreleasepool {
        int a=(r+1+j)%3;
        double before=p->gpu_seconds;
        uint64_t calls=p->dispatches,start=clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
        CHECK(!mt_plan_begin(p));
        for(int rep=0;rep<REPS;rep++) {
            unsigned tile=a==2?4:1;
            for(unsigned i=0;i<(a?1:m);i++) {
                MTLSize group;
                id<MTLComputeCommandEncoder> e=enc(p,ids[a],&group);
                CHECK(e);
                [e setBuffer:obj(w) offset:0 atIndex:0];
                [e setBuffer:obj(x) offset:i*k*4 atIndex:1];
                [e setBuffer:obj(y[a]) offset:i*n*4 atIndex:2];
                if(a) [e setBytes:shape length:sizeof(shape) atIndex:3];
                else [e setBytes:&k length:sizeof(k) atIndex:3];
                [e dispatchThreadgroups:MTLSizeMake(n,a?(m+tile-1)/tile:1,1)
                   threadsPerThreadgroup:group];
            }
        }
        CHECK(!mt_plan_end(p));
        uint64_t elapsed=clock_gettime_nsec_np(CLOCK_UPTIME_RAW)-start;
        CHECK(p->dispatches-calls==REPS*(a?1:m));
        if(r>=0) {
            gpu[a][r]=(p->gpu_seconds-before)*1e6/REPS;
            wall[a][r]=elapsed*1e-3/REPS;
            CHECK(gpu[a][r]>0);
        }
    }
    float *ref=mt_metal_buffer_data(y[0]);
    double worst=0,maxabs=0;
    int exact=1;
    for(int a=0;a<3;a++) {
        float *out=mt_metal_buffer_data(y[a]);
        double err=0,norm=0;
        for(unsigned i=0;i<m*n;i++) {
            CHECK(isfinite(out[i]));
            double d=(double)out[i]-ref[i];
            err+=d*d;norm+=(double)ref[i]*ref[i];maxabs=fmax(maxabs,fabs(d));
        }
        for(unsigned i=m*n;i<m*n+4;i++) CHECK(isnan(out[i]));
        worst=fmax(worst,sqrt(err/fmax(norm,1e-30)));
        if(memcmp(ref,out,m*n*4)) exact=0;
    }
    double b=median(gpu[0]),one=median(gpu[1]),four=median(gpu[2]);
    printf("%s M=%u K=%u N=%u bitwise=%d l2=%.3g max=%.3g gpu_us=%.2f/%.2f/%.2f batch=%.3fx reuse=%.3fx combined=%.3fx wall_us=%.2f/%.2f/%.2f\n",
           q8?"Q8_0":"F32",m,k,n,exact,worst,maxabs,b,one,four,b/one,one/four,b/four,
           median(wall[0]),median(wall[1]),median(wall[2]));
    CHECK(worst<1e-5 && maxabs<1e-3);
    for(int a=0;a<3;a++) mt_metal_buffer_free(y[a]);
    mt_metal_buffer_free(x);mt_metal_buffer_free(w);
}
int main(void) {
    @autoreleasepool {
        MTMetal *ctx=mt_metal_create(); CHECK(ctx);
        ctx->profile=1;
        MTMetalPlan *p=mt_plan_create(ctx); CHECK(p);
        for(int q=0;q<=1;q++) {
            unsigned ids[]={q?2u:0u,addPipeline(p,q,1),addPipeline(p,q,4)};
            unsigned d=q?1024:576,f=q?3072:1536;
            run(p,q,ids,1,d,d);
            run(p,q,ids,5,96,64);
            run(p,q,ids,4,d,d);
            run(p,q,ids,8,d,d);
            run(p,q,ids,8,d,f);
            run(p,q,ids,8,f,d);
        }
        mt_plan_free(p);mt_metal_destroy(ctx);
        puts("Metal projection 12/12 PASS");
    }
    return 0;
}
