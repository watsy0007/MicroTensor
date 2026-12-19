#include "metal_runtime.m"
#include "metal_ops.h"
#import <objc/runtime.h>
#include <math.h>
static char ops_key;
static NSString *const ops_source = @"#include <metal_stdlib>\nusing namespace metal;\n"
"kernel void rms(device const float*x [[buffer(0)]],device const float*a [[buffer(1)]],device float*y [[buffer(2)]],constant uint&n [[buffer(3)]],constant uint&pos [[buffer(4)]],constant float&eps [[buffer(5)]],uint r [[threadgroup_position_in_grid]],uint l [[thread_index_in_simdgroup]],uint w [[threads_per_simdgroup]]){float s=0;for(uint j=l;j<n;j+=w){float v=x[ulong(r)*n+j];s=fma(v,v,s);}float k=rsqrt(simd_sum(s)/float(n)+eps);for(uint j=l;j<n;j+=w)y[ulong(r)*n+j]=x[ulong(r)*n+j]*k*a[j];}\n"
"kernel void rope(device const float*x [[buffer(0)]],device const float*a [[buffer(1)]],device float*y [[buffer(2)]],constant uint&n [[buffer(3)]],constant uint&pos [[buffer(4)]],constant float&base [[buffer(5)]],uint i [[thread_position_in_grid]]){uint h=n/2;uint j=i%h;ulong k=ulong(i/h)*n+j;float t=float(pos)*pow(base,-2.0f*float(j)/float(n));float c=cos(t),s=sin(t);float u=x[k],v=x[k+h];y[k]=u*c-v*s;y[k+h]=u*s+v*c;}\n"
"kernel void silu(device const float*x [[buffer(0)]],device const float*a [[buffer(1)]],device float*y [[buffer(2)]],uint i [[thread_position_in_grid]]){y[i]=(x[i]/(1.0f+exp(-x[i])))*a[i];}\n"
"kernel void residual(device const float*x [[buffer(0)]],device const float*a [[buffer(1)]],device float*y [[buffer(2)]],uint i [[thread_position_in_grid]]){y[i]=x[i]+a[i];}\n";
int mt_metal_op(MTMetal*c,unsigned op,MTMetalBuffer*x,MTMetalBuffer*a,MTMetalBuffer*y,unsigned rows,unsigned cols,unsigned pos,float param){
 size_t n=(size_t)rows*cols;
 if(!c||!x||!y||op>3||!rows||!cols||n>UINT32_MAX||x==y||a==y||x->bytes/4<n||y->bytes/4<n) return -1;
 if(op!=MT_ROPE&&(!a||a->bytes/4<(op==MT_RMS?cols:n)))return -1;
 if((op==MT_ROPE&&(cols%2||!isfinite(param)||param<=0))||(op==MT_RMS&&(!isfinite(param)||param<=0)))return -1;
 @autoreleasepool {
 id<MTLCommandQueue> q=(__bridge id)c->queue; id<MTLDevice>d=q.device;
 id<MTLBuffer> xb=(__bridge id)x->object,yb=(__bridge id)y->object,ab=a?(__bridge id)a->object:xb;
 if(xb.device!=d||yb.device!=d||ab.device!=d)return -1;
 NSArray *ps=objc_getAssociatedObject(q,&ops_key);
 if(!ps){NSError*err=nil;id<MTLLibrary>lib=[d newLibraryWithSource:ops_source options:nil error:&err];if(!lib){NSLog(@"%@",err);return -1;} NSMutableArray *p=[NSMutableArray array];for(NSString*name in @[@"rms",@"rope",@"silu",@"residual"]){id<MTLFunction>f=[lib newFunctionWithName:name];if(!f)return -1;id<MTLComputePipelineState>s=[d newComputePipelineStateWithFunction:f error:&err];if(!s){NSLog(@"%@",err);return -1;}[p addObject:s];}ps=p;objc_setAssociatedObject(q,&ops_key,ps,OBJC_ASSOCIATION_RETAIN_NONATOMIC);}
 id<MTLComputePipelineState>p=ps[op];id<MTLCommandBuffer>cmd=[q commandBuffer];if(!cmd)return -1;id<MTLComputeCommandEncoder>e=[cmd computeCommandEncoder];if(!e)return -1;
 [e setComputePipelineState:p];[e setBuffer:xb offset:0 atIndex:0];[e setBuffer:ab offset:0 atIndex:1];[e setBuffer:yb offset:0 atIndex:2];
 if(op<=MT_ROPE){[e setBytes:&cols length:4 atIndex:3];[e setBytes:&pos length:4 atIndex:4];[e setBytes:&param length:4 atIndex:5];}
 MTLSize g=MTLSizeMake(p.threadExecutionWidth,1,1);if(op==MT_RMS)[e dispatchThreadgroups:MTLSizeMake(rows,1,1) threadsPerThreadgroup:g];else [e dispatchThreads:MTLSizeMake(op==MT_ROPE?n/2:n,1,1) threadsPerThreadgroup:g];
 [e endEncoding];[cmd commit];[cmd waitUntilCompleted];if(cmd.status!=MTLCommandBufferStatusCompleted){NSLog(@"%@",cmd.error);return -1;}return 0;
 }
}
