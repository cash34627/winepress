// Compares ways to enlarge a picture: time on the graphics chip, and likeness to the
// same scene drawn at full size.   upscale SHADERS.metal NAMES.txt SMALL.ppm LARGE.ppm OUT-FOLDER
#import <Metal/Metal.h>
#import <MetalFX/MetalFX.h>
#import <QuartzCore/QuartzCore.h>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <map>
#include <string>
#include <vector>
#include <algorithm>
#include <functional>
struct Pic{int w=0,h=0;std::vector<unsigned char>p;};
static Pic load(const char*n){Pic o;FILE*f=fopen(n,"rb");if(!f||fscanf(f,"P6 %d %d 255",&o.w,&o.h)!=2)exit(3);fgetc(f);std::vector<unsigned char>t(o.w*o.h*3);fread(t.data(),1,t.size(),f);fclose(f);o.p.resize(o.w*o.h*4);for(int i=0;i<o.w*o.h;i++){o.p[i*4]=t[i*3+2];o.p[i*4+1]=t[i*3+1];o.p[i*4+2]=t[i*3];o.p[i*4+3]=255;}return o;}
static double psnr(const Pic&a,const Pic&b){double s=0;for(size_t i=0;i<a.p.size();i++)if(i%4!=3){double d=a.p[i]-b.p[i];s+=d*d;}s/=a.w*(double)a.h*3;return 10*log10(65025/s);}
static float lum(const Pic&a,int x,int y){const unsigned char*q=&a.p[(y*a.w+x)*4];return .114f*q[0]+.587f*q[1]+.299f*q[2];}
static double ssim(const Pic&a,const Pic&b){double t=0;long n=0;for(int y=0;y+8<=a.h;y+=4)for(int x=0;x+8<=a.w;x+=4){double ma=0,mb=0,va=0,vb=0,c=0;for(int j=0;j<8;j++)for(int i=0;i<8;i++){double p=lum(a,x+i,y+j),q=lum(b,x+i,y+j);ma+=p;mb+=q;va+=p*p;vb+=q*q;c+=p*q;}ma/=64;mb/=64;va=va/64-ma*ma;vb=vb/64-mb*mb;c=c/64-ma*mb;t+=(2*ma*mb+6.5)*(2*c+58.5)/((ma*ma+mb*mb+6.5)*(va+vb+58.5));n++;}return t/n;}
int main(int argc,char**v){@autoreleasepool{
 id<MTLDevice>D=MTLCreateSystemDefaultDevice();id<MTLCommandQueue>Q=[D newCommandQueue];Pic lo=load(v[3]),hi=load(v[4]);NSError*e=nil;
 id<MTLLibrary>L=[D newLibraryWithSource:[NSString stringWithContentsOfFile:@(v[1]) encoding:NSUTF8StringEncoding error:nil] options:nil error:&e];if(!L){NSLog(@"%@",e);return 1;}
 std::map<std::string,std::string>nm;{FILE*f=fopen(v[2],"r");char a[99],b[99];while(fscanf(f,"%98s %98s",a,b)==2)nm[a]=b;fclose(f);}
 const MTLPixelFormat F=MTLPixelFormatBGRA8Unorm;auto pipe=[&](const char*n){MTLRenderPipelineDescriptor*d=[MTLRenderPipelineDescriptor new];d.vertexFunction=[L newFunctionWithName:@(nm["whole"].c_str())];d.fragmentFunction=[L newFunctionWithName:@(nm[n].c_str())];d.colorAttachments[0].pixelFormat=F;id<MTLRenderPipelineState>p=[D newRenderPipelineStateWithDescriptor:d error:&e];if(!p)NSLog(@"%s %@",n,e);return p;};
 id<MTLRenderPipelineState>refine=pipe("refine"),sharpen=nm.count("sharpen")?pipe("sharpen"):nil,easu=pipe("enlarge");
 auto tex=[&](int w,int h,MTLTextureUsage u,MTLStorageMode s){MTLTextureDescriptor*d=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:F width:w height:h mipmapped:NO];d.usage=u;d.storageMode=s;return [D newTextureWithDescriptor:d];};
 MTLStorageMode host=D.hasUnifiedMemory?MTLStorageModeShared:MTLStorageModeManaged;id<MTLTexture>in0=tex(lo.w,lo.h,MTLTextureUsageShaderRead,host);[in0 replaceRegion:MTLRegionMake2D(0,0,lo.w,lo.h) mipmapLevel:0 withBytes:lo.p.data() bytesPerRow:lo.w*4];
 id<MTLTexture>in=tex(lo.w,lo.h,MTLTextureUsageShaderRead|MTLTextureUsageRenderTarget,MTLStorageModePrivate);{id<MTLCommandBuffer>b=[Q commandBuffer];id<MTLBlitCommandEncoder>x=[b blitCommandEncoder];[x copyFromTexture:in0 toTexture:in];[x endEncoding];[b commit];[b waitUntilCompleted];}
 MTLFXSpatialScalerDescriptor*sd=[MTLFXSpatialScalerDescriptor new];sd.colorTextureFormat=F;sd.outputTextureFormat=F;sd.inputWidth=lo.w;sd.inputHeight=lo.h;sd.outputWidth=hi.w;sd.outputHeight=hi.h;sd.colorProcessingMode=MTLFXSpatialScalerColorProcessingModePerceptual;id<MTLFXSpatialScaler>fx=[MTLFXSpatialScalerDescriptor supportsDevice:D]?[sd newSpatialScalerWithDevice:D]:nil;
 CAMetalLayer*ly=[CAMetalLayer layer];ly.device=D;ly.pixelFormat=F;ly.framebufferOnly=NO;ly.drawableSize=CGSizeMake(hi.w,hi.h);id<CAMetalDrawable>dr=[ly nextDrawable];printf("MetalFX %s; a screen picture: storage %lu, usage %lu; MetalFX wants usage %lu\n",fx?"yes":"no",(unsigned long)dr.texture.storageMode,(unsigned long)dr.texture.usage,(unsigned long)fx.outputTextureUsage);
 MTLTextureUsage U=MTLTextureUsageShaderRead|MTLTextureUsageRenderTarget|(fx?fx.outputTextureUsage:0)|MTLTextureUsageShaderWrite;id<MTLTexture>clean=tex(lo.w,lo.h,U,MTLStorageModePrivate),large=tex(hi.w,hi.h,U,MTLStorageModePrivate),out=tex(hi.w,hi.h,U,MTLStorageModePrivate),back=tex(hi.w,hi.h,MTLTextureUsageShaderRead,host);
 auto pass=[&](id<MTLCommandBuffer>b,id<MTLRenderPipelineState>p,id<MTLTexture>f,id<MTLTexture>t,float dn,float sh){MTLRenderPassDescriptor*r=[MTLRenderPassDescriptor renderPassDescriptor];r.colorAttachments[0].texture=t;r.colorAttachments[0].loadAction=MTLLoadActionDontCare;r.colorAttachments[0].storeAction=MTLStoreActionStore;id<MTLRenderCommandEncoder>x=[b renderCommandEncoderWithDescriptor:r];float q[8]={0,0,0,0,dn,sh,(float)f.width,(float)f.height};[x setRenderPipelineState:p];[x setFragmentTexture:f atIndex:0];[x setFragmentBytes:q length:32 atIndex:0];MTLSamplerDescriptor*s=[MTLSamplerDescriptor new];static id<MTLSamplerState>S=[D newSamplerStateWithDescriptor:s];[x setFragmentSamplerState:S atIndex:0];[x drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];[x endEncoding];};
 auto up=[&](id<MTLCommandBuffer>b,id<MTLTexture>f,id<MTLTexture>t){if(fx){fx.colorTexture=f;fx.outputTexture=t;[fx encodeToCommandBuffer:b];}else pass(b,easu,f,t,0,0);};
 struct Way{const char*n;std::function<void(id<MTLCommandBuffer>)>f;};std::vector<Way>ways;
 ways.push_back({"enlarging only",[&](id<MTLCommandBuffer>b){up(b,in,out);}});
 if(sharpen)ways.push_back({"1.3.0: enlarge, then sharpen",[&](id<MTLCommandBuffer>b){up(b,in,large);pass(b,sharpen,large,out,0,fx?.55f:.75f);}});
 for(float s:{.5f,.8f,1.f})for(float d:{0.f,1.f}){char*n;asprintf(&n,"new: sharpen %.1f%s, then enlarge",s,d>0?" and denoise":"");ways.push_back({n,[&,s,d](id<MTLCommandBuffer>b){pass(b,refine,in,clean,d,s);up(b,clean,out);}});}
 std::map<int,std::vector<double>>t;for(int k=0;k<25;k++)for(size_t w=0;w<ways.size();w++)@autoreleasepool{id<MTLCommandBuffer>b=[Q commandBuffer];for(int j=0;j<4;j++)ways[w].f(b);[b commit];[b waitUntilCompleted];if(b.error)NSLog(@"%@",b.error);t[w].push_back((b.GPUEndTime-b.GPUStartTime)*250);}
 for(size_t w=0;w<ways.size();w++){id<MTLCommandBuffer>b=[Q commandBuffer];ways[w].f(b);id<MTLBlitCommandEncoder>x=[b blitCommandEncoder];[x copyFromTexture:out toTexture:back];if(host==MTLStorageModeManaged)[x synchronizeResource:back];[x endEncoding];[b commit];[b waitUntilCompleted];Pic r;r.w=hi.w;r.h=hi.h;r.p.resize(hi.p.size());[back getBytes:r.p.data() bytesPerRow:r.w*4 fromRegion:MTLRegionMake2D(0,0,r.w,r.h) mipmapLevel:0];auto q=t[w];std::sort(q.begin(),q.end());
  printf("%-44s %6.2f ms   PSNR %.2f   SSIM %.4f\n",ways[w].n,q[q.size()/2],psnr(r,hi),ssim(r,hi));char f[999];snprintf(f,999,"%s/up%zu.ppm",v[5],w);FILE*o=fopen(f,"wb");fprintf(o,"P6 700 440 255\n");for(int y=900;y<1340&&y<r.h;y++)for(int xx=1200;xx<1900;xx++){unsigned char*p=&r.p[(y*r.w+xx)*4];unsigned char c[3]={p[2],p[1],p[0]};fwrite(c,1,3,o);}fclose(o);}
}return 0;}
