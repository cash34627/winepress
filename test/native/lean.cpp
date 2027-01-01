// Random drawing, computing, copying and clearing on textures that are render targets and may be written by shaders.
// Prints one number for everything that could be read back: it must not depend on how the engine keeps them.
#include <windows.h>
#include <d3d11_1.h>
#include <d3dcompiler.h>
#include <stdio.h>
#include <algorithm>
using std::max;using std::min;
#define OK(x) do{HRESULT h_=(x);if(FAILED(h_)){printf("fail line %d %08lx\n",__LINE__,h_);fflush(stdout);ExitProcess(1);}}while(0)
static const char*src=R"(
cbuffer K:register(b0){float4 k;uint4 n;};
Texture2D t0:register(t0);Texture2D t1:register(t1);SamplerState s0:register(s0);
RWTexture2D<OUT> u0:register(u0);RWTexture2D<OUT> u1:register(u1);
float4 vs(uint id:SV_VertexID):SV_Position{return float4(id==1?3:-1,id==2?3:-1,0.5,1);}
float4 ps(float4 p:SV_Position):SV_Target{uint2 q=uint2(p.xy);return t0.Load(int3(q%n.xy,0))*0.5+t1.Load(int3(q%n.zw,0))*0.25+k*(float)((q.x^q.y)&3)*0.125;}
float4 pu(float4 p:SV_Position):SV_Target{uint2 q=uint2(p.xy);float4 v=ps(p);if((q.x+q.y)%3==0)u1[q]=(OUT)(v+k);return v;}
[numthreads(8,8,1)]void cs(uint3 i:SV_DispatchThreadID){if((i.x+i.y*3)%5!=0)u0[i.xy]=(OUT)(t0.Load(int3(i.xy%n.xy,0))*0.5+k*(float)(i.x%7)*0.125);}
)";
static unsigned long long R=88172645463325252ull;static unsigned rnd(unsigned n){R^=R<<13;R^=R>>7;R^=R<<17;return (unsigned)(R>>20)%n;}
enum{N=10};static ID3D11Device*D;static ID3D11ShaderResourceView*sv[N][2];static ID3D11RenderTargetView*rv[N][4];static ID3D11UnorderedAccessView*uv[N][2];static ID3D11Texture2D*tx[N],*st[N];static D3D11_TEXTURE2D_DESC de[N];
static ID3D11VertexShader*vs;static ID3D11PixelShader*ps,*pu[2];static ID3D11ComputeShader*cs[2];static ID3D11Buffer*cb;static ID3D11SamplerState*ss;
static const DXGI_FORMAT F[5]={DXGI_FORMAT_R16G16B16A16_FLOAT,DXGI_FORMAT_R8G8B8A8_UNORM,DXGI_FORMAT_R11G11B10_FLOAT,DXGI_FORMAT_R32_FLOAT,DXGI_FORMAT_R16G16_FLOAT};
static unsigned made;
static void make(int i){if(tx[i]){tx[i]->Release();st[i]->Release();for(auto*&v:sv[i])if(v)v->Release(),v=0;for(auto*&v:rv[i])if(v)v->Release(),v=0;for(auto*&v:uv[i])if(v)v->Release(),v=0;}
 auto&d=de[i];d={};d.Width=64+rnd(200);d.Height=64+rnd(200);d.MipLevels=1+rnd(3);d.ArraySize=1+(rnd(3)==0)*rnd(3);d.Format=F[(made++)%5];d.SampleDesc.Count=1;d.BindFlags=D3D11_BIND_RENDER_TARGET|D3D11_BIND_UNORDERED_ACCESS|D3D11_BIND_SHADER_RESOURCE;if(d.MipLevels>1)d.MiscFlags=D3D11_RESOURCE_MISC_GENERATE_MIPS;OK(D->CreateTexture2D(&d,0,&tx[i]));
 auto s=d;s.Usage=D3D11_USAGE_STAGING;s.BindFlags=0;s.MiscFlags=0;s.CPUAccessFlags=D3D11_CPU_ACCESS_READ;OK(D->CreateTexture2D(&s,0,&st[i]));
 unsigned sl=rnd(d.ArraySize);D3D11_SHADER_RESOURCE_VIEW_DESC a={d.Format,D3D11_SRV_DIMENSION_TEXTURE2DARRAY};a.Texture2DArray={0,d.MipLevels,sl,1};
 if(d.ArraySize==1){a.ViewDimension=D3D11_SRV_DIMENSION_TEXTURE2D;a.Texture2D={0,d.MipLevels};}else{a.ViewDimension=D3D11_SRV_DIMENSION_TEXTURE2D;a.Texture2D={0,d.MipLevels};}
 OK(D->CreateShaderResourceView(tx[i],&a,&sv[i][0]));a.Texture2D={d.MipLevels-1,1};OK(D->CreateShaderResourceView(tx[i],&a,&sv[i][1]));
 for(int j=0;j<4;j++){D3D11_RENDER_TARGET_VIEW_DESC r={d.Format,D3D11_RTV_DIMENSION_TEXTURE2DARRAY};r.Texture2DArray={j?rnd(d.MipLevels):0,j?rnd(d.ArraySize):0,1};OK(D->CreateRenderTargetView(tx[i],&r,&rv[i][j]));}
 for(int j=0;j<2;j++){D3D11_UNORDERED_ACCESS_VIEW_DESC u={d.Format,D3D11_UAV_DIMENSION_TEXTURE2D};u.Texture2D={j?rnd(d.MipLevels):0};OK(D->CreateUnorderedAccessView(tx[i],&u,&uv[i][j]));}}
static void consts(ID3D11DeviceContext*X,int a,int b){struct{float k[4];unsigned n[4];}c={{rnd(9)/8.f,rnd(9)/8.f,rnd(9)/8.f,rnd(9)/8.f},{de[a].Width>>2,de[a].Height>>2,de[b].Width>>2,de[b].Height>>2}};X->UpdateSubresource(cb,0,0,&c,0,0);}
static int pa=-1,pb=-1; // what pixel shaders still have bound, on purpose
static int ty(int i){return de[i].Format==DXGI_FORMAT_R32_FLOAT;}
static void step(ID3D11DeviceContext*X){int a=rnd(N),b=rnd(N),c=rnd(N);if(a==c||b==c)return;ID3D11ShaderResourceView*z[2]={0,0};ID3D11UnorderedAccessView*zu=0;
 switch(rnd(12)){
 case 0:case 1:{float f[4]={rnd(9)/8.f,rnd(9)/8.f,rnd(9)/8.f,1};X->ClearRenderTargetView(rv[c][rnd(4)],f);break;}
 case 2:case 3:case 4:case 5:case 6:{int w=rnd(7)==0;int j=rnd(4);if(w&&(a==b))w=0;D3D11_RENDER_TARGET_VIEW_DESC r;rv[c][j]->GetDesc(&r);D3D11_VIEWPORT vp={0,0,(float)max(1u,de[c].Width>>r.Texture2DArray.MipSlice),(float)max(1u,de[c].Height>>r.Texture2DArray.MipSlice),0,1};
  int keep=pa>=0&&pa!=c&&pb!=c&&rnd(2);if(keep){a=pa;b=pb;}consts(X,a,b);X->RSSetViewports(1,&vp);X->VSSetShader(vs,0,0);X->PSSetConstantBuffers(0,1,&cb);X->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
  int e=rnd(N);if(w&&e!=a&&e!=b&&e!=c){X->OMSetRenderTargetsAndUnorderedAccessViews(1,&rv[c][j],0,1,1,&uv[e][0],0);X->PSSetShader(pu[ty(e)],0,0);}else{w=0;X->OMSetRenderTargets(1,&rv[c][j],0);X->PSSetShader(ps,0,0);}
  if(!keep){ID3D11ShaderResourceView*s[2]={sv[a][0],sv[b][0]};X->PSSetShaderResources(0,2,s);pa=a;pb=b;}for(unsigned k=1+rnd(2);k--;)X->Draw(3,0);ID3D11RenderTargetView*n=0;X->OMSetRenderTargetsAndUnorderedAccessViews(1,&n,0,1,1,&zu,0);break;}
 case 7:{consts(X,a,b);X->CSSetShader(cs[ty(c)],0,0);X->CSSetConstantBuffers(0,1,&cb);X->CSSetUnorderedAccessViews(0,1,&uv[c][rnd(2)],0);X->CSSetShaderResources(0,1,&sv[a][0]);X->Dispatch(1+rnd(20),1+rnd(20),1);X->CSSetUnorderedAccessViews(0,1,&zu,0);X->CSSetShaderResources(0,1,z);if(pa==c||pb==c)X->Flush();break;}
 case 8:if(!rnd(3)){if(rnd(2)){float f[4]={.5f,rnd(5)/4.f,.25f,1};X->ClearUnorderedAccessViewFloat(uv[c][rnd(2)],f);}else if(de[c].Format!=DXGI_FORMAT_R11G11B10_FLOAT){unsigned f[4]={rnd(200),rnd(200),3,4};X->ClearUnorderedAccessViewUint(uv[c][rnd(2)],f);}}break;
 case 9:for(a=0;a<N;a++)if(a!=c&&de[a].Format==de[c].Format){D3D11_BOX x={0,0,0,min(de[a].Width,de[c].Width)/2,min(de[a].Height,de[c].Height)/2,1};X->CopySubresourceRegion(tx[c],0,rnd(8),rnd(8),0,tx[a],0,&x);break;}break;
 case 10:if(de[c].MipLevels>1)X->GenerateMips(sv[c][0]);break;
 case 11:X->Flush();break;}}
static ID3DBlob*comp(const char*e,const char*t,const char*o){D3D_SHADER_MACRO m[2]={{"OUT",o},{0}};ID3DBlob*b=0,*r=0;if(FAILED(D3DCompile(src,strlen(src),0,m,0,e,t,0,0,&b,&r))){puts(r?(char*)r->GetBufferPointer():"?");fflush(stdout);ExitProcess(1);}return b;}
int main(int c,char**v){int n=c>1?atoi(v[1]):3000;if(c>2)R^=atoi(v[2])*7919ull;for(int i=0;i<20;i++)rnd(2);ID3D11DeviceContext*X;D3D_FEATURE_LEVEL w=D3D_FEATURE_LEVEL_11_1;OK(D3D11CreateDevice(0,D3D_DRIVER_TYPE_HARDWARE,0,0,&w,1,D3D11_SDK_VERSION,&D,0,&X));
 ID3DBlob*b=comp("vs","vs_5_0","float4");OK(D->CreateVertexShader(b->GetBufferPointer(),b->GetBufferSize(),0,&vs));b=comp("ps","ps_5_0","float4");OK(D->CreatePixelShader(b->GetBufferPointer(),b->GetBufferSize(),0,&ps));
 for(int i=0;i<2;i++){b=comp("pu","ps_5_0",i?"float":"float4");OK(D->CreatePixelShader(b->GetBufferPointer(),b->GetBufferSize(),0,&pu[i]));b=comp("cs","cs_5_0",i?"float":"float4");OK(D->CreateComputeShader(b->GetBufferPointer(),b->GetBufferSize(),0,&cs[i]));}
 D3D11_BUFFER_DESC d={32,D3D11_USAGE_DEFAULT,D3D11_BIND_CONSTANT_BUFFER};OK(D->CreateBuffer(&d,0,&cb));for(int i=0;i<N;i++)make(i);
 unsigned long long H=1469598103934665603ull;
 for(int q=0;q<n;q++){
  if(rnd(40)==0){ID3D11DeviceContext*Z;ID3D11CommandList*l;OK(D->CreateDeferredContext(0,&Z));int sa=pa,sb=pb;pa=pb=-1;for(int i=rnd(12);i>=0;i--)step(Z);OK(Z->FinishCommandList(0,&l));pa=sa;pb=sb;for(int i=rnd(4);i>0;i--)step(X);int r=rnd(2);X->ExecuteCommandList(l,r);if(!r)pa=pb=-1;if(rnd(3)==0){X->ExecuteCommandList(l,1);}l->Release();Z->Release();}
  else if(rnd(60)==0){int i=rnd(N);if(i!=pa&&i!=pb)make(i);}
  else step(X);
  if(q%150==149||q==n-1)for(int i=0;i<N;i++){X->CopyResource(st[i],tx[i]);for(unsigned s=0;s<de[i].ArraySize*de[i].MipLevels;s++){D3D11_MAPPED_SUBRESOURCE m;OK(X->Map(st[i],s,D3D11_MAP_READ,0,&m));unsigned mip=s%de[i].MipLevels,W=max(1u,de[i].Width>>mip),h=max(1u,de[i].Height>>mip),B=de[i].Format==DXGI_FORMAT_R16G16B16A16_FLOAT?8:4;for(unsigned y=0;y<h;y++){unsigned*p=(unsigned*)((char*)m.pData+y*m.RowPitch);for(unsigned x=0;x<W*B/4;x++)H=(H^p[x])*1099511628211ull;}X->Unmap(st[i],s);}if(c>3)printf("%d %d %016llx\n",q,i,H);}}
 printf("SUM %016llx after %d steps, %u textures\n",H,n,made);fflush(stdout);TerminateProcess(GetCurrentProcess(),0);}
