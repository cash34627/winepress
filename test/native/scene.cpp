// One Unreal-like deferred frame, drawn through Winepress's engine without Windows or a window.
// scene FRAMES DRAWS WIDTH HEIGHT OUT.ppm
#include <windows.h>
#include <d3d11_1.h>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cmath>
#include <vector>
#include <string>
#include <chrono>
#include <time.h>
#include "scene_shaders.h"
extern "C" HRESULT WINAPI D3D11CreateDevice(IDXGIAdapter*,D3D_DRIVER_TYPE,HMODULE,UINT,const D3D_FEATURE_LEVEL*,UINT,UINT,ID3D11Device**,D3D_FEATURE_LEVEL*,ID3D11DeviceContext**);
extern "C" double gpu_ms(int reset); // from the platform part
extern "C" void gpu_start(void);
#define OK(x) do{HRESULT h_=(x);if(FAILED(h_)){printf("fail line %d %08x\n",__LINE__,(unsigned)h_);fflush(stdout);_Exit(1);}}while(0)
static ID3D11Device*D;static ID3D11DeviceContext*X;
static unsigned rs=1;static unsigned rnd(){rs=rs*1664525u+1013904223u;return rs>>8;}static float rf(){return (rnd()&0xffff)/65535.f;}
struct Tex{ID3D11Texture2D*t=0;ID3D11RenderTargetView*r=0;ID3D11ShaderResourceView*s=0;ID3D11UnorderedAccessView*u=0;int w=0,h=0;};
static Tex tex(int w,int h,DXGI_FORMAT f,DXGI_FORMAT v,UINT bind,int mips=1){Tex o;o.w=w;o.h=h;D3D11_TEXTURE2D_DESC d={(UINT)w,(UINT)h,(UINT)mips,1,f,{1,0},D3D11_USAGE_DEFAULT,bind,0,0};OK(D->CreateTexture2D(&d,0,&o.t));
 if(bind&D3D11_BIND_RENDER_TARGET){D3D11_RENDER_TARGET_VIEW_DESC r={};r.Format=v;r.ViewDimension=D3D11_RTV_DIMENSION_TEXTURE2D;OK(D->CreateRenderTargetView(o.t,&r,&o.r));}
 if(bind&D3D11_BIND_SHADER_RESOURCE){D3D11_SHADER_RESOURCE_VIEW_DESC s={};s.Format=v;s.ViewDimension=D3D11_SRV_DIMENSION_TEXTURE2D;s.Texture2D.MipLevels=mips;OK(D->CreateShaderResourceView(o.t,&s,&o.s));}
 if(bind&D3D11_BIND_UNORDERED_ACCESS){D3D11_UNORDERED_ACCESS_VIEW_DESC u={};u.Format=v;u.ViewDimension=D3D11_UAV_DIMENSION_TEXTURE2D;OK(D->CreateUnorderedAccessView(o.t,&u,&o.u));}return o;}
static ID3D11Buffer*buf(UINT n,D3D11_USAGE u,UINT bind,const void*p=0,UINT misc=0,UINT stride=0){D3D11_BUFFER_DESC d={n,u,bind,u==D3D11_USAGE_DYNAMIC?(UINT)D3D11_CPU_ACCESS_WRITE:0u,misc,stride};D3D11_SUBRESOURCE_DATA s={p,0,0};ID3D11Buffer*b;OK(D->CreateBuffer(&d,p?&s:0,&b));return b;}
static void put(ID3D11Buffer*b,const void*p,size_t n){D3D11_MAPPED_SUBRESOURCE m;OK(X->Map(b,0,D3D11_MAP_WRITE_DISCARD,0,&m));memcpy(m.pData,p,n);X->Unmap(b,0);}
struct M4{float m[16];};static M4 mul(const M4&a,const M4&b){M4 r;for(int i=0;i<4;i++)for(int j=0;j<4;j++){float s=0;for(int k=0;k<4;k++)s+=a.m[k*4+i]*b.m[j*4+k];r.m[j*4+i]=s;}return r;}
struct View{M4 vp;float cam[4],res[4],jit[4],light[4],misc[4];};
#define PS(n) ID3D11PixelShader*n;OK(D->CreatePixelShader(sh_##n,sizeof sh_##n,0,&n))
#define VS(n) ID3D11VertexShader*n;OK(D->CreateVertexShader(sh_##n,sizeof sh_##n,0,&n))
#define CS(n) ID3D11ComputeShader*n;OK(D->CreateComputeShader(sh_##n,sizeof sh_##n,0,&n))
static double cpu_ms(){timespec t;clock_gettime(CLOCK_PROCESS_CPUTIME_ID,&t);return t.tv_sec*1e3+t.tv_nsec/1e6;}
static double thr_ms(){timespec t;clock_gettime(CLOCK_THREAD_CPUTIME_ID,&t);return t.tv_sec*1e3+t.tv_nsec/1e6;}
static double now_ms(){return std::chrono::duration<double,std::milli>(std::chrono::steady_clock::now().time_since_epoch()).count();}
int main(int c,char**v){
 int frames=c>1?atoi(v[1]):60,draws=c>2?atoi(v[2]):1500,W=c>3?atoi(v[3]):1440,H=c>4?atoi(v[4]):900;const char*out=c>5?v[5]:0;
 gpu_start();
 D3D_FEATURE_LEVEL w=D3D_FEATURE_LEVEL_11_0;OK(D3D11CreateDevice(0,D3D_DRIVER_TYPE_HARDWARE,0,0,&w,1,D3D11_SDK_VERSION,&D,0,&X));
 VS(basevs);VS(depthvs);VS(fullvs);VS(uivs);PS(baseps);PS(maskedps);PS(maskps);PS(hzbps);PS(hzb0ps);PS(aops);PS(lightps);PS(localps);PS(ssrps);PS(fogps);PS(transps);PS(downps);PS(blurps);PS(taaps);PS(toneps);PS(fxaaps);PS(uips);CS(gridcs);CS(lightcs);CS(histcs);
 D3D11_INPUT_ELEMENT_DESC ie[4]={{"ATTRIBUTE",0,DXGI_FORMAT_R32G32B32_FLOAT,0,0,D3D11_INPUT_PER_VERTEX_DATA,0},{"ATTRIBUTE",1,DXGI_FORMAT_R8G8B8A8_UNORM,1,0,D3D11_INPUT_PER_VERTEX_DATA,0},{"ATTRIBUTE",2,DXGI_FORMAT_R8G8B8A8_UNORM,1,4,D3D11_INPUT_PER_VERTEX_DATA,0},{"ATTRIBUTE",3,DXGI_FORMAT_R16G16_FLOAT,2,0,D3D11_INPUT_PER_VERTEX_DATA,0}},
  ue[2]={{"ATTRIBUTE",0,DXGI_FORMAT_R32G32_FLOAT,0,0,D3D11_INPUT_PER_VERTEX_DATA,0},{"ATTRIBUTE",1,DXGI_FORMAT_R32G32_FLOAT,0,8,D3D11_INPUT_PER_VERTEX_DATA,0}};
 ID3D11InputLayout*il,*ild,*ilu;OK(D->CreateInputLayout(ie,4,sh_basevs,sizeof sh_basevs,&il));OK(D->CreateInputLayout(ie,1,sh_depthvs,sizeof sh_depthvs,&ild));OK(D->CreateInputLayout(ue,2,sh_uivs,sizeof sh_uivs,&ilu));
 // things to look at: lumpy balls of several sizes
 const int NM=24;struct Mesh{ID3D11Buffer*p,*t,*u,*i;UINT n;}mesh[NM];
 for(int k=0;k<NM;k++){int r=10+(k%6)*7,s=r*2;std::vector<float>p;std::vector<unsigned>t;std::vector<unsigned short>u,ix;for(int y=0;y<=r;y++)for(int x=0;x<=s;x++){float a=x*6.28318f/s,b=y*3.14159f/r;float n[3]={sinf(b)*cosf(a),sinf(b)*sinf(a),cosf(b)};float q=1+.15f*sinf(a*(3+k%5))*sinf(b*(2+k%4));for(int j=0;j<3;j++)p.push_back(n[j]*q);
   auto e=[](float f){return (unsigned)((f*.5f+.5f)*255+.5f);};t.push_back(e(-sinf(a))|e(cosf(a))<<8|e(0)<<16|255u<<24);t.push_back(e(n[0])|e(n[1])<<8|e(n[2])<<16|255u<<24);auto hf=[](float f)->unsigned short{if(f<=0)return 0;int ex;float m=frexpf(f,&ex);return (unsigned short)(((ex+14)<<10)|((int)((m*2-1)*1024)&1023));};u.push_back(hf(x*4.f/s+.01f));u.push_back(hf(y*2.f/r+.01f));}
  for(int y=0;y<r;y++)for(int x=0;x<s;x++){int a=y*(s+1)+x,b=a+s+1;unsigned short q[6]={(unsigned short)a,(unsigned short)b,(unsigned short)(a+1),(unsigned short)(a+1),(unsigned short)b,(unsigned short)(b+1)};ix.insert(ix.end(),q,q+6);}
  mesh[k]={buf(p.size()*4,D3D11_USAGE_IMMUTABLE,D3D11_BIND_VERTEX_BUFFER,p.data()),buf(t.size()*4,D3D11_USAGE_IMMUTABLE,D3D11_BIND_VERTEX_BUFFER,t.data()),buf(u.size()*2,D3D11_USAGE_IMMUTABLE,D3D11_BIND_VERTEX_BUFFER,u.data()),buf(ix.size()*2,D3D11_USAGE_IMMUTABLE,D3D11_BIND_INDEX_BUFFER,ix.data()),(UINT)ix.size()};}
 const int NT=192;ID3D11ShaderResourceView*st[NT];
 for(int k=0;k<NT;k++){const int Z=256;std::vector<std::vector<unsigned>>mm;std::vector<unsigned>a(Z*Z);int f=4<<(k%4);float cr=.3f+.7f*rf(),cg=.3f+.7f*rf(),cb=.3f+.7f*rf();for(int y=0;y<Z;y++)for(int x=0;x<Z;x++){float g=.6f+.4f*sinf(x*6.28318f*f/Z)*sinf(y*6.28318f*f/Z);if(k%3==1)a[y*Z+x]=(unsigned)(128+60*sinf(x*6.28318f*f/Z))|(unsigned)(128+60*sinf(y*6.28318f*f/Z))<<8|0xffff0000u;else a[y*Z+x]=(unsigned)(g*cr*255)|(unsigned)(g*cg*255)<<8|(unsigned)(g*cb*255)<<16|(unsigned)(((x/16+y/16)%5?1:0)*255)<<24;}
  mm.push_back(a);for(int z=Z/2;z;z/=2){std::vector<unsigned>b(z*z),&q=mm.back();for(int y=0;y<z;y++)for(int x=0;x<z;x++){unsigned r=0;for(int j=0;j<4;j++){int s=0;for(int i=0;i<4;i++)s+=q[(y*2+(i>>1))*z*2+x*2+(i&1)]>>(j*8)&255;r|=(unsigned)(s/4)<<(j*8);}b[y*z+x]=r;}mm.push_back(b);}
  D3D11_TEXTURE2D_DESC d={Z,Z,(UINT)mm.size(),1,DXGI_FORMAT_R8G8B8A8_TYPELESS,{1,0},D3D11_USAGE_IMMUTABLE,D3D11_BIND_SHADER_RESOURCE,0,0};std::vector<D3D11_SUBRESOURCE_DATA>sd;for(size_t i=0;i<mm.size();i++)sd.push_back({mm[i].data(),(UINT)((Z>>i)*4),0});ID3D11Texture2D*t;OK(D->CreateTexture2D(&d,sd.data(),&t));D3D11_SHADER_RESOURCE_VIEW_DESC s={};s.Format=k%3==0?DXGI_FORMAT_R8G8B8A8_UNORM_SRGB:DXGI_FORMAT_R8G8B8A8_UNORM;s.ViewDimension=D3D11_SRV_DIMENSION_TEXTURE2D;s.Texture2D.MipLevels=-1;OK(D->CreateShaderResourceView(t,&s,&st[k]));}
 const UINT RS=D3D11_BIND_RENDER_TARGET|D3D11_BIND_SHADER_RESOURCE;const DXGI_FORMAT F16=DXGI_FORMAT_R16G16B16A16_FLOAT,F11=DXGI_FORMAT_R11G11B10_FLOAT,B8=DXGI_FORMAT_B8G8R8A8_UNORM,B8T=DXGI_FORMAT_B8G8R8A8_TYPELESS;
 auto depth=[&](int w,int h,DXGI_FORMAT t,DXGI_FORMAT d,DXGI_FORMAT s,ID3D11DepthStencilView**dv,ID3D11DepthStencilView**ro,ID3D11ShaderResourceView**sv){D3D11_TEXTURE2D_DESC q={(UINT)w,(UINT)h,1,1,t,{1,0},D3D11_USAGE_DEFAULT,D3D11_BIND_DEPTH_STENCIL|D3D11_BIND_SHADER_RESOURCE,0,0};ID3D11Texture2D*x;OK(D->CreateTexture2D(&q,0,&x));D3D11_DEPTH_STENCIL_VIEW_DESC z={};z.Format=d;z.ViewDimension=D3D11_DSV_DIMENSION_TEXTURE2D;OK(D->CreateDepthStencilView(x,&z,dv));if(ro){z.Flags=D3D11_DSV_READ_ONLY_DEPTH|D3D11_DSV_READ_ONLY_STENCIL;OK(D->CreateDepthStencilView(x,&z,ro));}D3D11_SHADER_RESOURCE_VIEW_DESC r={};r.Format=s;r.ViewDimension=D3D11_SRV_DIMENSION_TEXTURE2D;r.Texture2D.MipLevels=1;OK(D->CreateShaderResourceView(x,&r,sv));};
 ID3D11DepthStencilView*dsv,*dro,*shd;ID3D11ShaderResourceView*dsr,*shs;depth(W,H,DXGI_FORMAT_R32G8X24_TYPELESS,DXGI_FORMAT_D32_FLOAT_S8X24_UINT,DXGI_FORMAT_R32_FLOAT_X8X24_TYPELESS,&dsv,&dro,&dsr);depth(2048,2048,DXGI_FORMAT_R16_TYPELESS,DXGI_FORMAT_D16_UNORM,DXGI_FORMAT_R16_UNORM,&shd,0,&shs);
 Tex sc=tex(W,H,F16,F16,RS),scopy=tex(W,H,F16,F16,RS),ga=tex(W,H,DXGI_FORMAT_R10G10B10A2_UNORM,DXGI_FORMAT_R10G10B10A2_UNORM,RS),gb=tex(W,H,B8T,B8,RS),gc=tex(W,H,B8T,B8,RS),gd=tex(W,H,B8T,B8,RS),ve=tex(W,H,DXGI_FORMAT_R16G16_UNORM,DXGI_FORMAT_R16G16_UNORM,RS),ao=tex(W/2,H/2,DXGI_FORMAT_R8_UNORM,DXGI_FORMAT_R8_UNORM,RS),ssr=tex(W/2,H/2,F16,F16,RS),his[2]={tex(W,H,F16,F16,RS),tex(W,H,F16,F16,RS)},ldr=tex(W,H,B8T,B8,RS),fin=tex(W,H,DXGI_FORMAT_R8G8B8A8_UNORM,DXGI_FORMAT_R8G8B8A8_UNORM,RS);
 // depth pyramid, one level at a time as Unreal does
 D3D11_TEXTURE2D_DESC hd={(UINT)W/2,(UINT)H/2,6,1,DXGI_FORMAT_R16_FLOAT,{1,0},D3D11_USAGE_DEFAULT,RS,0,0};ID3D11Texture2D*hz;OK(D->CreateTexture2D(&hd,0,&hz));ID3D11RenderTargetView*hr[6];ID3D11ShaderResourceView*hs[6],*hall;OK(D->CreateShaderResourceView(hz,0,&hall));for(int i=0;i<6;i++){D3D11_RENDER_TARGET_VIEW_DESC r={};r.Format=hd.Format;r.ViewDimension=D3D11_RTV_DIMENSION_TEXTURE2D;r.Texture2D.MipSlice=i;OK(D->CreateRenderTargetView(hz,&r,&hr[i]));D3D11_SHADER_RESOURCE_VIEW_DESC s={};s.Format=hd.Format;s.ViewDimension=D3D11_SRV_DIMENSION_TEXTURE2D;s.Texture2D={(UINT)i,1};OK(D->CreateShaderResourceView(hz,&s,&hs[i]));}
 Tex dn[6],bl[6],bt[6];for(int i=0;i<6;i++){int w=W>>(i+1),h=H>>(i+1);dn[i]=tex(w,h,F11,F11,RS);bl[i]=tex(w,h,F11,F11,RS);bt[i]=tex(w,h,F11,F11,RS);}
 Tex histo=tex(W/16,H/16,F16,F16,D3D11_BIND_SHADER_RESOURCE|D3D11_BIND_UNORDERED_ACCESS);
 struct LI{float a[8];};std::vector<LI>li(256);for(auto&l:li){float r=3+rf()*4;l={{rf()*46-23,rf()*46-23,8+rf()*25,1/(r*r),rf()*20,rf()*20,rf()*20,0}};}
 ID3D11Buffer*lb0=buf(256*32,D3D11_USAGE_DYNAMIC,D3D11_BIND_SHADER_RESOURCE,li.data(),D3D11_RESOURCE_MISC_BUFFER_STRUCTURED,32),*lb1=buf(256*32,D3D11_USAGE_DEFAULT,D3D11_BIND_SHADER_RESOURCE|D3D11_BIND_UNORDERED_ACCESS,0,D3D11_RESOURCE_MISC_BUFFER_STRUCTURED,32),*grid=buf(32*16*16*4,D3D11_USAGE_DEFAULT,D3D11_BIND_SHADER_RESOURCE|D3D11_BIND_UNORDERED_ACCESS);
 ID3D11ShaderResourceView*ls0,*ls1,*gs;ID3D11UnorderedAccessView*lu,*gu;OK(D->CreateShaderResourceView(lb0,0,&ls0));OK(D->CreateShaderResourceView(lb1,0,&ls1));OK(D->CreateUnorderedAccessView(lb1,0,&lu));{D3D11_SHADER_RESOURCE_VIEW_DESC s={};s.Format=DXGI_FORMAT_R32_UINT;s.ViewDimension=D3D11_SRV_DIMENSION_BUFFER;s.Buffer.NumElements=32*16*16;OK(D->CreateShaderResourceView(grid,&s,&gs));D3D11_UNORDERED_ACCESS_VIEW_DESC u={};u.Format=DXGI_FORMAT_R32_UINT;u.ViewDimension=D3D11_UAV_DIMENSION_BUFFER;u.Buffer.NumElements=32*16*16;OK(D->CreateUnorderedAccessView(grid,&u,&gu));}
 ID3D11Buffer*cv=buf(256,D3D11_USAGE_DYNAMIC,D3D11_BIND_CONSTANT_BUFFER),*csv=buf(256,D3D11_USAGE_DYNAMIC,D3D11_BIND_CONSTANT_BUFFER);const int NP=1024;ID3D11Buffer*cp[NP],*cm[64],*cl=buf(256,D3D11_USAGE_DYNAMIC,D3D11_BIND_CONSTANT_BUFFER);for(auto&b:cp)b=buf(256,D3D11_USAGE_DYNAMIC,D3D11_BIND_CONSTANT_BUFFER);
 for(int i=0;i<64;i++){float m[32]={1+rf(),1+rf(),0,0,4,.3f,6,.4f*(i&1),.8f,.1f,.2f,1,.5f,.15f,.9f,0,.2f,.2f,.3f,0,rf()*(i%9==0),rf()*(i%9==0),0,0};cm[i]=buf(128,D3D11_USAGE_IMMUTABLE,D3D11_BIND_CONSTANT_BUFFER,m);}
 ID3D11Buffer*uiv=buf(65536,D3D11_USAGE_DYNAMIC,D3D11_BIND_VERTEX_BUFFER);
 ID3D11SamplerState*sm[3];D3D11_SAMPLER_DESC sd={D3D11_FILTER_ANISOTROPIC,D3D11_TEXTURE_ADDRESS_WRAP,D3D11_TEXTURE_ADDRESS_WRAP,D3D11_TEXTURE_ADDRESS_WRAP,0,8,D3D11_COMPARISON_NEVER,{},0,99};OK(D->CreateSamplerState(&sd,&sm[0]));sd.Filter=D3D11_FILTER_MIN_MAG_MIP_POINT;sd.AddressU=sd.AddressV=D3D11_TEXTURE_ADDRESS_CLAMP;OK(D->CreateSamplerState(&sd,&sm[1]));sd.Filter=D3D11_FILTER_COMPARISON_MIN_MAG_LINEAR_MIP_POINT;sd.ComparisonFunc=D3D11_COMPARISON_LESS_EQUAL;OK(D->CreateSamplerState(&sd,&sm[2]));ID3D11SamplerState*lin;sd.Filter=D3D11_FILTER_MIN_MAG_LINEAR_MIP_POINT;OK(D->CreateSamplerState(&sd,&lin));ID3D11SamplerState*post[3]={lin,sm[1],sm[2]};
 auto ds=[&](bool z,bool wr,D3D11_COMPARISON_FUNC f,bool st){D3D11_DEPTH_STENCIL_DESC d={};d.DepthEnable=z;d.DepthWriteMask=wr?D3D11_DEPTH_WRITE_MASK_ALL:D3D11_DEPTH_WRITE_MASK_ZERO;d.DepthFunc=f;d.StencilEnable=st;d.StencilReadMask=255;d.StencilWriteMask=wr?255:0;D3D11_DEPTH_STENCILOP_DESC o={D3D11_STENCIL_OP_KEEP,D3D11_STENCIL_OP_KEEP,wr?D3D11_STENCIL_OP_REPLACE:D3D11_STENCIL_OP_KEEP,D3D11_COMPARISON_ALWAYS};d.FrontFace=d.BackFace=o;ID3D11DepthStencilState*s;OK(D->CreateDepthStencilState(&d,&s));return s;};
 auto *dw=ds(true,true,D3D11_COMPARISON_GREATER_EQUAL,true),*dsw=ds(true,true,D3D11_COMPARISON_LESS_EQUAL,false),*dr=ds(true,false,D3D11_COMPARISON_GREATER_EQUAL,false),*dn0=ds(false,false,D3D11_COMPARISON_ALWAYS,false);
 auto bs=[&](bool e,D3D11_BLEND s,D3D11_BLEND q){D3D11_BLEND_DESC d={};d.RenderTarget[0]={e,s,q,D3D11_BLEND_OP_ADD,D3D11_BLEND_ONE,D3D11_BLEND_ZERO,D3D11_BLEND_OP_ADD,15};ID3D11BlendState*b;OK(D->CreateBlendState(&d,&b));return b;};
 auto *bo=bs(false,D3D11_BLEND_ONE,D3D11_BLEND_ZERO),*ba=bs(true,D3D11_BLEND_ONE,D3D11_BLEND_ONE),*bt0=bs(true,D3D11_BLEND_SRC_ALPHA,D3D11_BLEND_INV_SRC_ALPHA),*bf=bs(true,D3D11_BLEND_ONE,D3D11_BLEND_SRC_ALPHA);
 D3D11_RASTERIZER_DESC rd={D3D11_FILL_SOLID,D3D11_CULL_NONE,FALSE,0,0,0,TRUE,FALSE,FALSE,FALSE};ID3D11RasterizerState*ra,*rs_;OK(D->CreateRasterizerState(&rd,&ra));rd.ScissorEnable=TRUE;OK(D->CreateRasterizerState(&rd,&rs_));
 struct Obj{float x,y,z,s,a;int m,mat,t;bool masked;};std::vector<Obj>ob(draws);for(auto&o:ob){float z=6+rf()*34;o={(rf()*2-1)*z*1.5f,(rf()*2-1)*z*.95f,z,.25f+rf()*1.3f,rf()*6.28f,(int)(rnd()%NM),(int)(rnd()%64),(int)(rnd()%(NT-8)),rnd()%7==0};}
 ID3D11Query*ev[3],*dj,*t0,*t1,*oq[32];{D3D11_QUERY_DESC q={D3D11_QUERY_EVENT,0};for(auto&e:ev)OK(D->CreateQuery(&q,&e));q.Query=D3D11_QUERY_TIMESTAMP_DISJOINT;OK(D->CreateQuery(&q,&dj));q.Query=D3D11_QUERY_TIMESTAMP;OK(D->CreateQuery(&q,&t0));OK(D->CreateQuery(&q,&t1));q.Query=D3D11_QUERY_OCCLUSION;for(auto&e:oq)OK(D->CreateQuery(&q,&e));}
 ID3D11ShaderResourceView*nul[10]={};UINT zero[3]={};
 auto vp=[&](float x,float y,float w,float h){D3D11_VIEWPORT p={x,y,w,h,0,1};X->RSSetViewports(1,&p);D3D11_RECT r={(LONG)x,(LONG)y,(LONG)(x+w),(LONG)(y+h)};X->RSSetScissorRects(1,&r);};
 auto M=[&](const Obj&o,float a){float s=o.s,ca=cosf(o.a+a),sa=sinf(o.a+a);M4 r={{ca*s,sa*s,0,0,-sa*s,ca*s,0,0,0,0,s,0,o.x,o.y,o.z,1}};return r;};
 if(getenv("TRAP")){ // a draw that fills its target for 40 frames and then only half of it: the rest must keep what was there
  const int Z=256;Tex t=tex(Z,Z,DXGI_FORMAT_R8G8B8A8_UNORM,DXGI_FORMAT_R8G8B8A8_UNORM,RS),g=tex(Z,Z,DXGI_FORMAT_R8G8B8A8_UNORM,DXGI_FORMAT_R8G8B8A8_UNORM,RS);float green[4]={0,1,0,1};X->ClearRenderTargetView(g.r,green);
  D3D11_TEXTURE2D_DESC d;t.t->GetDesc(&d);d.Usage=D3D11_USAGE_STAGING;d.BindFlags=0;d.CPUAccessFlags=D3D11_CPU_ACCESS_READ;ID3D11Texture2D*rb;OK(D->CreateTexture2D(&d,0,&rb));
  int bad=0,last=-1,wrong=0;
  for(int k=0;k<70;k++){float e=k<40?1.f:0.f,q[24]={-1,1,0,0,e,1,1,0,-1,-1,0,1,-1,-1,0,1,e,1,1,0,e,-1,1,1};put(uiv,q,96);X->CopyResource(t.t,g.t);
   ID3D11RenderTargetView*r=t.r;X->OMSetRenderTargets(1,&r,0);vp(0,0,Z,Z);X->RSSetState(ra);X->OMSetDepthStencilState(dn0,0);X->OMSetBlendState(bo,0,~0u);X->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);X->IASetInputLayout(ilu);X->VSSetShader(uivs,0,0);X->PSSetShader(uips,0,0);X->PSSetSamplers(0,3,sm);UINT s=16;X->IASetVertexBuffers(0,1,&uiv,&s,zero);X->PSSetShaderResources(0,1,&st[3]);X->Draw(6,0);
   X->CopyResource(rb,t.t);D3D11_MAPPED_SUBRESOURCE m;OK(X->Map(rb,0,D3D11_MAP_READ,0,&m));unsigned l=((unsigned*)((char*)m.pData+100*m.RowPitch))[60],h=((unsigned*)((char*)m.pData+100*m.RowPitch))[200];X->Unmap(rb,0);
   if((l&0xff)<90||(l>>24)==255)wrong++;if(k<40?(h>>24)==255||(h&0xff)<90:h!=0xff00ff00u){if(k<40)wrong++;else{bad++;last=k;}}}
  printf("trap: %d wrong where it drew; %d frames without the old picture beside it, last of them %d frames after the change\n",wrong,bad,last<0?-1:last-40);fflush(stdout);_Exit(wrong||last>=48);}
 double g0=0,c0=0,m0=0,w0=0;int warm=8;
 for(int k=0;k<frames;k++){
  // NEWS=n: n effects that were never seen before turn up in frame 60. How long does the picture stand still?
  static const int news=getenv("NEWS")?atoi(getenv("NEWS")):0;static double before=0,longest=0;
  {double t=now_ms();if(k>60&&k<=100&&t-before>longest)longest=t-before;before=t;if(k==100&&news){printf("%d new effects: the longest frame took %.0f ms\n",news,longest);fflush(stdout);}}
  if(k==warm){X->Flush();gpu_ms(1);c0=cpu_ms();m0=thr_ms();w0=now_ms();}
  float T=k*.02f;X->Begin(dj);X->End(t0);
  View V={};{float n=.1f,f0=1.f/1.6f,f1=1.f;M4 p={{f0,0,0,0,0,f1,0,0,0,0,0,1,0,0,n,0}};M4 cam={{1,0,0,0,0,1,0,0,0,0,1,0,-sinf(T)*.5f,-cosf(T)*.3f,0,1}};V.vp=mul(p,cam);}
  float a1[20]={0,0,0,1,(float)W,(float)H,1.f/W,1.f/H,(float)(k&1),0,0,0,.4f,.5f,-.77f,0,T,0,0,0};memcpy(V.cam,a1,80);put(cv,&V,sizeof V);
  View SV=V;SV.vp={{1/25.f,0,0,0,0,1/25.f,0,0,.2f/25,.1f/25,1/45.f,0,0,0,0,1}};
  if(k%4==0){for(int i=0;i<256;i++)li[i].a[4]=6+6*sinf(i+T);}put(lb0,li.data(),256*32);
  ID3D11Buffer*vb[3]={cv,0,0};X->VSSetConstantBuffers(0,1,vb);X->PSSetConstantBuffers(0,1,vb);X->CSSetConstantBuffers(0,1,vb);X->PSSetSamplers(0,3,sm);X->RSSetState(ra);X->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
  auto prim=[&](int i){const Obj&o=ob[i];struct{M4 w;float b[4],c[4];}q={M(o,T*(i%3)),{o.x,o.y,o.z,o.s},{.2f,.4f,.6f,.8f}};ID3D11Buffer*b=cp[i%NP];put(b,&q,sizeof q);X->VSSetConstantBuffers(1,1,&b);X->PSSetConstantBuffers(1,1,&b);};
  // lights
  X->CSSetShader(lightcs,0,0);X->CSSetShaderResources(0,1,&ls0);{ID3D11UnorderedAccessView*u[2]={0,lu};X->CSSetUnorderedAccessViews(0,2,u,0);X->Dispatch(4,1,1);u[1]=0;u[0]=gu;X->CSSetUnorderedAccessViews(0,2,u,0);X->CSSetShader(gridcs,0,0);X->CSSetShaderResources(0,1,&ls1);X->Dispatch(4,4,1);u[0]=0;X->CSSetUnorderedAccessViews(0,1,u,0);X->CSSetShaderResources(0,1,nul);}
  // shadows: four parts of one texture
  put(csv,&SV,sizeof SV);X->VSSetConstantBuffers(0,1,&csv);X->OMSetRenderTargets(0,0,shd);X->ClearDepthStencilView(shd,D3D11_CLEAR_DEPTH,1,0);X->OMSetDepthStencilState(dsw,0);X->OMSetBlendState(bo,0,~0u);X->IASetInputLayout(ild);X->VSSetShader(depthvs,0,0);X->PSSetShader(0,0,0);
  for(int s=0;s<4;s++){vp((s&1)*1024.f,(s>>1)*1024.f,1024,1024);for(int i=s;i<draws;i+=6){prim(i);Mesh&e=mesh[ob[i].m];UINT st1=12;X->IASetVertexBuffers(0,1,&e.p,&st1,zero);X->IASetIndexBuffer(e.i,DXGI_FORMAT_R16_UINT,0);X->DrawIndexed(e.n,0,0);}}
  X->VSSetConstantBuffers(0,1,&cv);vp(0,0,(float)W,(float)H);
  // depth first, for the solid things
  X->OMSetRenderTargets(0,0,dsv);X->ClearDepthStencilView(dsv,D3D11_CLEAR_DEPTH|D3D11_CLEAR_STENCIL,0,0);X->OMSetDepthStencilState(dw,1);
  for(int i=0;i<draws;i+=2)if(!ob[i].masked){prim(i);Mesh&e=mesh[ob[i].m];UINT st1=12;X->IASetVertexBuffers(0,1,&e.p,&st1,zero);X->IASetIndexBuffer(e.i,DXGI_FORMAT_R16_UINT,0);X->DrawIndexed(e.n,0,0);}
  // occlusion tests
  X->OMSetDepthStencilState(dr,0);for(int q=0;q<32;q++){X->Begin(oq[q]);prim(q*7%draws);Mesh&e=mesh[0];UINT st1=12;X->IASetVertexBuffers(0,1,&e.p,&st1,zero);X->IASetIndexBuffer(e.i,DXGI_FORMAT_R16_UINT,0);X->DrawIndexed(e.n,0,0);X->End(oq[q]);}
  auto full=[&](ID3D11PixelShader*p,ID3D11RenderTargetView*r,int w,int h,std::initializer_list<ID3D11ShaderResourceView*>l,UINT first=0){X->OMSetRenderTargets(1,&r,0);vp(0,0,(float)w,(float)h);X->PSSetShader(p,0,0);std::vector<ID3D11ShaderResourceView*>a(l);X->PSSetShaderResources(first,a.size(),a.data());X->Draw(3,0);X->PSSetShaderResources(0,10,nul);};
  auto begin_post=[&]{X->IASetInputLayout(0);X->VSSetShader(fullvs,0,0);X->OMSetDepthStencilState(dn0,0);X->OMSetBlendState(bo,0,~0u);X->PSSetSamplers(0,3,post);};
  begin_post();full(hzb0ps,hr[0],W/2,H/2,{dsr},6);for(int i=1;i<6;i++)full(hzbps,hr[i],W>>(i+1),H>>(i+1),{hs[i-1]});
  // surfaces
  X->PSSetSamplers(0,3,sm);{ID3D11RenderTargetView*r[6]={sc.r,ga.r,gb.r,gc.r,gd.r,ve.r};float cl0[4]={};X->ClearRenderTargetView(sc.r,cl0);X->OMSetRenderTargets(6,r,dsv);if(getenv("CLEARG"))for(int i=1;i<6;i++)X->ClearRenderTargetView(r[i],cl0);}
  vp(0,0,(float)W,(float)H);X->OMSetDepthStencilState(dw,1);X->IASetInputLayout(il);X->VSSetShader(basevs,0,0);
  auto draw=[&](int i){const Obj&o=ob[i];prim(i);X->VSSetConstantBuffers(2,1,&cm[o.mat]);X->PSSetConstantBuffers(2,1,&cm[o.mat]);int t=o.t/3*3;ID3D11ShaderResourceView*s[6]={st[t],st[t+1],st[t+2],st[(t+4)/3*3+1],st[(t+7)%NT],st[(t*5+3)%NT]};X->PSSetShaderResources(0,6,s);Mesh&e=mesh[o.m];ID3D11Buffer*b[3]={e.p,e.t,e.u};UINT sr[3]={12,8,4};X->IASetVertexBuffers(0,3,b,sr,zero);X->IASetIndexBuffer(e.i,DXGI_FORMAT_R16_UINT,0);X->DrawIndexed(e.n,0,0);};
  X->PSSetShader(baseps,0,0);for(int i=0;i<draws;i++)if(!ob[i].masked){if(news&&k>=60)X->OMSetBlendState(bo,0,1u|(unsigned)(i%news+1+(getenv("SALT")?atoi(getenv("SALT")):0)*64)<<1);draw(i);}if(news)X->OMSetBlendState(bo,0,~0u);X->PSSetShader(maskedps,0,0);for(int i=0;i<draws;i++)if(ob[i].masked)draw(i);
  X->PSSetShaderResources(0,10,nul);begin_post();
  full(aops,ao.r,W/2,H/2,{ga.s,0,0,0,0,0,dsr});
  // light, added to what the surfaces gave off
  X->OMSetBlendState(ba,0,~0u);full(lightps,sc.r,W,H,{ga.s,gb.s,gc.s,ao.s,0,0,dsr,shs,ls1,gs});
  X->RSSetState(rs_);{ID3D11RenderTargetView*r=sc.r;X->OMSetRenderTargets(1,&r,dro);X->OMSetDepthStencilState(dr,0);X->PSSetShader(localps,0,0);ID3D11ShaderResourceView*a[7]={ga.s,gb.s,gc.s,0,0,0,dsr};X->PSSetShaderResources(0,7,a);X->PSSetConstantBuffers(2,1,&cl);for(int i=0;i<24;i++){float d[8]={sinf(i*1.7f+T)*9,cosf(i*2.3f)*6,10+i*.6f,1/36.f,8,6+i*.2f,5,0};put(cl,d,32);D3D11_RECT rc={(LONG)(W*(i%6)/7),(LONG)(H*(i/6)/5),(LONG)(W*(i%6+2)/7),(LONG)(H*(i/6+2)/5)};X->RSSetScissorRects(1,&rc);X->Draw(3,0);}X->PSSetShaderResources(0,7,nul);}X->RSSetState(ra);
  X->OMSetDepthStencilState(dn0,0);X->CopyResource(scopy.t,sc.t);X->OMSetBlendState(bo,0,~0u);
  full(ssrps,ssr.r,W/2,H/2,{ga.s,0,0,0,scopy.s,hall,dsr});
  X->OMSetBlendState(bf,0,~0u);full(fogps,sc.r,W,H,{0,0,0,0,0,0,dsr});
  // glass
  {ID3D11RenderTargetView*r=sc.r;X->OMSetRenderTargets(1,&r,dro);X->OMSetDepthStencilState(dr,0);X->OMSetBlendState(bt0,0,~0u);X->IASetInputLayout(il);X->VSSetShader(basevs,0,0);X->PSSetShader(transps,0,0);X->PSSetSamplers(0,3,sm);for(int i=0;i<60&&i<draws;i++){Obj&o=ob[i*3%draws];int sv=o.t;(void)sv;prim(i*3%draws);X->VSSetConstantBuffers(2,1,&cm[o.mat]);ID3D11ShaderResourceView*s[5]={st[o.t],0,0,0,scopy.s};X->PSSetShaderResources(0,5,s);Mesh&e=mesh[o.m];ID3D11Buffer*b[3]={e.p,e.t,e.u};UINT sr[3]={12,8,4};X->IASetVertexBuffers(0,3,b,sr,zero);X->IASetIndexBuffer(e.i,DXGI_FORMAT_R16_UINT,0);X->DrawIndexed(e.n,0,0);}X->PSSetShaderResources(0,10,nul);}
  // picture effects
  begin_post();Tex&hn=his[k&1],&ho=his[~k&1];full(taaps,hn.r,W,H,{sc.s,ho.s,ve.s});
  View P=V;for(int i=0;i<6;i++){Tex&s=i?dn[i-1]:hn;P.misc[2]=.5f/s.w;P.misc[3]=.5f/s.h;put(cv,&P,sizeof P);full(downps,dn[i].r,dn[i].w,dn[i].h,{s.s});}
  X->CSSetShader(histcs,0,0);X->CSSetShaderResources(0,1,&dn[1].s);X->CSSetUnorderedAccessViews(0,1,&histo.u,0);X->Dispatch(W/128+1,H/128+1,1);{ID3D11UnorderedAccessView*u=0;X->CSSetUnorderedAccessViews(0,1,&u,0);X->CSSetShaderResources(0,1,nul);}
  for(int i=5;i>=1;i--){P.misc[2]=1.f/dn[i].w;P.misc[3]=0;put(cv,&P,sizeof P);full(blurps,bt[i].r,bt[i].w,bt[i].h,{dn[i].s});P.misc[2]=0;P.misc[3]=1.f/dn[i].h;put(cv,&P,sizeof P);full(blurps,bl[i].r,bl[i].w,bl[i].h,{bt[i].s,i<5?bl[i+1].s:0});}
  put(cv,&V,sizeof V);full(toneps,ldr.r,W,H,{hn.s,bl[1].s});full(fxaaps,fin.r,W,H,{ldr.s});
  // interface on top, in pieces that change every frame
  {ID3D11RenderTargetView*r=fin.r;X->OMSetRenderTargets(1,&r,0);X->OMSetBlendState(bt0,0,~0u);X->IASetInputLayout(ilu);X->VSSetShader(uivs,0,0);X->PSSetShader(uips,0,0);UINT s=16;for(int i=0;i<20;i++){float x=-.95f+i*.09f,y=.9f,z=.07f;float q[24]={x,y,0,0,x+z,y,1,0,x,y-z,0,1,x,y-z,0,1,x+z,y,1,0,x+z,y-z,1,1};put(uiv,q,96);X->IASetVertexBuffers(0,1,&uiv,&s,zero);X->PSSetShaderResources(0,1,&st[i*3]);X->Draw(6,0);}X->PSSetShaderResources(0,1,nul);}
  X->End(t1);X->End(dj);X->End(ev[k%3]);X->Flush();
  if(k>=2){BOOL b;while(X->GetData(ev[(k+1)%3],&b,4,0)==S_FALSE){timespec q={0,200000};nanosleep(&q,0);}}
 }
 double c1=cpu_ms(),m1=thr_ms();for(int i=0;i<3;i++){BOOL b;while(X->GetData(ev[i],&b,4,0)==S_FALSE){timespec q={0,200000};nanosleep(&q,0);}}
 double w1=now_ms();int n=frames-warm;g0=gpu_ms(0);printf("per frame: gpu %.3f ms, wall %.3f ms, all threads %.3f ms, game thread %.3f ms\n",g0/n,(w1-w0)/n,(c1-c0)/n,(m1-m0)/n);
 {D3D11_TEXTURE2D_DESC d;fin.t->GetDesc(&d);d.Usage=D3D11_USAGE_STAGING;d.BindFlags=0;d.CPUAccessFlags=D3D11_CPU_ACCESS_READ;ID3D11Texture2D*s;OK(D->CreateTexture2D(&d,0,&s));X->CopyResource(s,fin.t);D3D11_MAPPED_SUBRESOURCE m;OK(X->Map(s,0,D3D11_MAP_READ,0,&m));unsigned long h=1469598103934665603ul;FILE*f=out?fopen(out,"wb"):0;if(f)fprintf(f,"P6 %d %d 255\n",W,H);for(int y=0;y<H;y++){unsigned char*p=(unsigned char*)m.pData+y*m.RowPitch;for(int x=0;x<W;x++){for(int j=0;j<3;j++)h=(h^p[x*4+j])*1099511628211ul;if(f)fwrite(p+x*4,1,3,f);}}if(f)fclose(f);printf("picture %016lx\n",h);}
 fflush(stdout);_Exit(0);}
