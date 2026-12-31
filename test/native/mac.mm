// Times what the graphics chip does, and counts the passes, by listening to Metal.
#import <Metal/Metal.h>
#import <objc/runtime.h>
#include <atomic>
#include <mutex>
static std::mutex lock_;static double total;static unsigned long passes,loads,stores,buffers;
static IMP commit_,render_;
static void commit(id self,SEL s){[self addCompletedHandler:^(id<MTLCommandBuffer> b){std::lock_guard<std::mutex> g(lock_);total+=(b.GPUEndTime-b.GPUStartTime)*1e3;buffers++;if(b.error)NSLog(@"error: %@",b.error);}];((void(*)(id,SEL))commit_)(self,s);}
static id render(id self,SEL s,MTLRenderPassDescriptor*d){{std::lock_guard<std::mutex> g(lock_);passes++;auto one=[&](MTLRenderPassAttachmentDescriptor*a){if(!a.texture)return;loads+=a.loadAction==MTLLoadActionLoad;stores+=a.storeAction!=MTLStoreActionDontCare;};for(int i=0;i<8;i++)one(d.colorAttachments[i]);one(d.depthAttachment);one(d.stencilAttachment);}return ((id(*)(id,SEL,id))render_)(self,s,d);}
extern "C" void gpu_start(void){@autoreleasepool{id<MTLDevice> d=MTLCreateSystemDefaultDevice();NSString*f=@"";for(int i=1;i<=9;i++)if([d supportsFamily:(MTLGPUFamily)(1000+i)])f=[f stringByAppendingFormat:@" apple%d",i];if([d supportsFamily:MTLGPUFamilyMac2])f=[f stringByAppendingString:@" mac2"];
 printf("chip %s,%s, shared memory %d, stage timing %d\n",d.name.UTF8String,f.UTF8String,d.hasUnifiedMemory,[d supportsCounterSampling:MTLCounterSamplingPointAtStageBoundary]);
 id<MTLCommandBuffer> b=[[d newCommandQueue] commandBuffer];Class c=object_getClass(b);Method m=class_getInstanceMethod(c,@selector(commit));commit_=method_getImplementation(m);class_replaceMethod(c,@selector(commit),(IMP)commit,method_getTypeEncoding(m));m=class_getInstanceMethod(c,@selector(renderCommandEncoderWithDescriptor:));render_=method_getImplementation(m);class_replaceMethod(c,@selector(renderCommandEncoderWithDescriptor:),(IMP)render,method_getTypeEncoding(m));}}
extern "C" double gpu_ms(int reset){std::lock_guard<std::mutex> g(lock_);if(!reset)printf("since the start: %lu passes, %lu loads, %lu stores, %lu command buffers\n",passes,loads,stores,buffers);double t=total;if(reset)total=0,passes=loads=stores=buffers=0;return t;}
