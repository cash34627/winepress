// What can this Mac's Metal device do that the engine relies on? Each line draws 64x64 and reads the middle.
#import <Metal/Metal.h>
#include <cstdio>
static NSString *src=@"#include <metal_stdlib>\nusing namespace metal;\n"
"struct O{float4 p[[position]];float2 u;};\n"
"struct A{const device float2*pos;texture2d<float>t;};\n"
"struct R{ulong pos;ulong t;};\n"
"static O mk(float2 p){return {float4(p,0,1),p*.5+.5};}\n"
"vertex O vid(uint i[[vertex_id]]){return mk(float2((i<<1)&2,i&2)*2-1);}\n"
"vertex O vbuf(uint i[[vertex_id]],const device float2*b[[buffer(0)]]){return mk(b[i]);}\n"
"vertex O varg(uint i[[vertex_id]],const device A&a[[buffer(0)]]){return mk(a.pos[i]);}\n"
"vertex O vraw(uint i[[vertex_id]],const device R&a[[buffer(0)]]){return mk(reinterpret_cast<const device float2*>(a.pos)[i]);}\n"
"fragment float4 red(){return float4(1,0,0,1);}\n"
"fragment float4 ftex(O o[[stage_in]],texture2d<float>t[[texture(0)]]){return t.read(uint2(1,1));}\n"
"fragment float4 farg(O o[[stage_in]],const device A&a[[buffer(0)]]){return a.t.read(uint2(1,1));}\n";
int main(){@autoreleasepool{id<MTLDevice>d=MTLCreateSystemDefaultDevice();
 printf("device %s metal3 %d mac2 %d common3 %d apple7 %d argument buffers tier %d\n",d.name.UTF8String,[d supportsFamily:MTLGPUFamilyMetal3],[d supportsFamily:MTLGPUFamilyMac2],[d supportsFamily:MTLGPUFamilyCommon3],[d supportsFamily:MTLGPUFamilyApple7],(int)d.argumentBuffersSupport);
 NSError*e=nil;MTLCompileOptions*co=[MTLCompileOptions new];co.languageVersion=MTLLanguageVersion3_1;id<MTLLibrary>l=[d newLibraryWithSource:src options:co error:&e];if(!l){printf("library: %s\n",e.description.UTF8String);return 1;}
 id<MTLCommandQueue>q=[d newCommandQueue];MTLTextureDescriptor*td=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:64 height:64 mipmapped:NO];td.usage=MTLTextureUsageRenderTarget|MTLTextureUsageShaderRead;td.storageMode=MTLStorageModePrivate;
 id<MTLTexture>rt=[d newTextureWithDescriptor:td],in=[d newTextureWithDescriptor:td];float tri[6]={-1,-1,3,-1,-1,3};id<MTLBuffer>vb=[d newBufferWithBytes:tri length:24 options:MTLResourceStorageModeShared],rb=[d newBufferWithLength:64*64*4 options:MTLResourceStorageModeShared];
 id<MTLBuffer>ab=[d newBufferWithLength:256 options:MTLResourceStorageModeShared];uint64_t*p=(uint64_t*)ab.contents;p[0]=vb.gpuAddress;MTLResourceID id_=in.gpuResourceID;memcpy(p+1,&id_,8);printf("buffer address %llx, texture id %llx\n",p[0],p[1]);
 const char*t[][3]={{"vid","red","plain triangle"},{"vbuf","red","corners from a bound buffer"},{"varg","red","corners through a typed table"},{"vraw","red","corners through a raw address"},{"vid","ftex","a bound texture"},{"vid","farg","a texture through a table"}};
 for(auto&k:t){MTLRenderPipelineDescriptor*pd=[MTLRenderPipelineDescriptor new];pd.vertexFunction=[l newFunctionWithName:@(k[0])];pd.fragmentFunction=[l newFunctionWithName:@(k[1])];pd.colorAttachments[0].pixelFormat=MTLPixelFormatRGBA8Unorm;id<MTLRenderPipelineState>ps=[d newRenderPipelineStateWithDescriptor:pd error:&e];if(!ps){printf("%s: no pipeline: %s\n",k[2],e.description.UTF8String);continue;}
  id<MTLCommandBuffer>b=[q commandBuffer];MTLRenderPassDescriptor*r=[MTLRenderPassDescriptor renderPassDescriptor];r.colorAttachments[0].texture=in;r.colorAttachments[0].loadAction=MTLLoadActionClear;r.colorAttachments[0].clearColor=MTLClearColorMake(1,0,0,1);r.colorAttachments[0].storeAction=MTLStoreActionStore;[[b renderCommandEncoderWithDescriptor:r] endEncoding];
  r.colorAttachments[0].texture=rt;r.colorAttachments[0].clearColor=MTLClearColorMake(0,1,0,1);id<MTLRenderCommandEncoder>x=[b renderCommandEncoderWithDescriptor:r];[x setRenderPipelineState:ps];bool table=k[0][1]=='a'||k[0][1]=='r';[x setVertexBuffer:table?ab:vb offset:0 atIndex:0];[x setFragmentBuffer:ab offset:0 atIndex:0];[x setFragmentTexture:in atIndex:0];[x useResource:vb usage:MTLResourceUsageRead stages:MTLRenderStageVertex];[x useResource:in usage:MTLResourceUsageRead stages:MTLRenderStageFragment];[x drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];[x endEncoding];
  id<MTLBlitCommandEncoder>c=[b blitCommandEncoder];[c copyFromTexture:rt sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0,0,0) sourceSize:MTLSizeMake(64,64,1) toBuffer:rb destinationOffset:0 destinationBytesPerRow:256 destinationBytesPerImage:256*64];[c endEncoding];[b commit];[b waitUntilCompleted];
  unsigned v=((unsigned*)rb.contents)[32*64+32];printf("%-32s %08x %s%s\n",k[2],v,v==0xff0000ffu?"drawn":"NOTHING DRAWN",b.error?b.error.description.UTF8String:"");}
}return 0;}
