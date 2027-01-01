// stress12.exe SECONDS SEED: a game-like load on DirectX 12 whose every tile is checked
#define WIDL_EXPLICIT_AGGREGATE_RETURNS
#include <windows.h>
#include <d3d12.h>
#include <dxgi1_4.h>
#include <d3dcompiler.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <vector>
#include <thread>
#include <random>
#include <atomic>
#include <functional>
#define T(x) do{HRESULT hr_=(x);if(FAILED(hr_)){printf("FAILED line %d %08lx\n",__LINE__,(long)hr_);fflush(stdout);TerminateProcess(GetCurrentProcess(),1);}}while(0)
#define ID(t) __uuidof(t)
template<class X> const IID&idof();
#define I(t) template<> const IID&idof<t>(){return IID_##t;}
I(ID3D12Device)I(ID3D12CommandQueue)I(ID3D12CommandAllocator)I(ID3D12GraphicsCommandList)I(ID3D12Resource)I(ID3D12Fence)I(ID3D12PipelineState)I(ID3D12RootSignature)I(ID3D12DescriptorHeap)I(ID3D12Heap)I(ID3D12CommandSignature)
#define P(p) idof<std::remove_reference_t<decltype(*(p))>>(),(void**)&(p)
#include "st12.h"
static const int N=3,W=4,TILES=256,PER=TILES/W;
static ID3D12Device*d;
static const char*HLSL=R"(
cbuffer A:register(b0){uint a;uint pad[63];} cbuffer B:register(b1){uint idx;uint base;}
Texture2D<uint4> t:register(t0); ByteAddressBuffer buf:register(t1); RWByteAddressBuffer o:register(u0);
float4 vs(uint v:SV_VertexID):SV_Position{return float4(v==1?3:-1,v==2?3:-1,0.5,1);}
uint ps(float4 p:SV_Position):SV_Target{return t.Load(int3(uint2(p.xy)%4,0)).x+buf.Load(idx*4)*256+a*65536;}
[numthreads(8,1,1)] void cs(uint3 i:SV_DispatchThreadID){o.Store(i.x*4,(base*13+i.x*3)&255);}
)";
static ID3DBlob*comp(const char*e,const char*m){ID3DBlob*b=0,*x=0;if(FAILED(D3DCompile(HLSL,strlen(HLSL),0,0,0,e,m,0,0,&b,&x))){printf("%s\n",x?(char*)x->GetBufferPointer():"compile");exit(1);}return b;}
static ID3D12Resource*buffer(UINT64 n,D3D12_HEAP_TYPE h,D3D12_RESOURCE_FLAGS f=D3D12_RESOURCE_FLAG_NONE){D3D12_HEAP_PROPERTIES p={h,(D3D12_CPU_PAGE_PROPERTY)0,(D3D12_MEMORY_POOL)0,1,1};D3D12_RESOURCE_DESC r={D3D12_RESOURCE_DIMENSION_BUFFER,0,n,1,1,1,DXGI_FORMAT_UNKNOWN,{1,0},D3D12_TEXTURE_LAYOUT_ROW_MAJOR,f};ID3D12Resource*o;
 T(d->CreateCommittedResource(&p,D3D12_HEAP_FLAG_NONE,&r,h==D3D12_HEAP_TYPE_UPLOAD?D3D12_RESOURCE_STATE_GENERIC_READ:h==D3D12_HEAP_TYPE_READBACK?D3D12_RESOURCE_STATE_COPY_DEST:D3D12_RESOURCE_STATE_COMMON,0,P(o)));return o;}
struct Cmd{ID3D12CommandAllocator*al;ID3D12GraphicsCommandList*l;void make(D3D12_COMMAND_LIST_TYPE t){T(d->CreateCommandAllocator(t,P(al)));T(d->CreateCommandList(0,t,al,0,P(l)));T(l->Close());}void open(){T(al->Reset());T(l->Reset(al,0));}};
struct Frame{Cmd copy,compute,gfx[W],end;ID3D12Resource*up,*cb,*uav,*rt,*back,*args;char*upp,*cbp,*argp;ID3D12Heap*heap;std::vector<IUnknown*>dead;UINT64 f=0;} fr[N];
static D3D12_RESOURCE_BARRIER tr(ID3D12Resource*r,D3D12_RESOURCE_STATES a,D3D12_RESOURCE_STATES b){D3D12_RESOURCE_BARRIER x={};x.Transition={r,D3D12_RESOURCE_BARRIER_ALL_SUBRESOURCES,a,b};return x;}
int main(int c,char**v){double secs=c>1?atof(v[1]):10;unsigned seed=c>2?atoi(v[2]):1;std::mt19937 rng(seed);setvbuf(stdout,0,_IONBF,0);
 T(D3D12CreateDevice(0,D3D_FEATURE_LEVEL_11_0,P(d)));ID3D12CommandQueue*qg,*qc,*qx;D3D12_COMMAND_QUEUE_DESC qd={};T(d->CreateCommandQueue(&qd,P(qg)));qd.Type=D3D12_COMMAND_LIST_TYPE_COMPUTE;T(d->CreateCommandQueue(&qd,P(qc)));qd.Type=D3D12_COMMAND_LIST_TYPE_COPY;T(d->CreateCommandQueue(&qd,P(qx)));
 ID3D12Fence*fg,*fc,*fx;T(d->CreateFence(0,D3D12_FENCE_FLAG_NONE,P(fg)));T(d->CreateFence(0,D3D12_FENCE_FLAG_NONE,P(fc)));T(d->CreateFence(0,D3D12_FENCE_FLAG_NONE,P(fx)));
 D3D12_DESCRIPTOR_RANGE ra={D3D12_DESCRIPTOR_RANGE_TYPE_SRV,1,0,0,0};D3D12_ROOT_PARAMETER rp[5]={};rp[0].ParameterType=D3D12_ROOT_PARAMETER_TYPE_CBV;rp[1].ParameterType=D3D12_ROOT_PARAMETER_TYPE_32BIT_CONSTANTS;rp[1].Constants={1,0,2};rp[2].ParameterType=D3D12_ROOT_PARAMETER_TYPE_DESCRIPTOR_TABLE;rp[2].DescriptorTable={1,&ra};rp[3].ParameterType=D3D12_ROOT_PARAMETER_TYPE_SRV;rp[3].Descriptor.ShaderRegister=1;rp[4].ParameterType=D3D12_ROOT_PARAMETER_TYPE_UAV;
 D3D12_ROOT_SIGNATURE_DESC rd={5,rp,0,0,D3D12_ROOT_SIGNATURE_FLAG_NONE};ID3DBlob*b=0,*x=0;T(D3D12SerializeRootSignature(&rd,D3D_ROOT_SIGNATURE_VERSION_1,&b,&x));ID3D12RootSignature*rs;T(d->CreateRootSignature(0,b->GetBufferPointer(),b->GetBufferSize(),P(rs)));
 
 auto newpso=[&](unsigned k){D3D12_GRAPHICS_PIPELINE_STATE_DESC g={};g.pRootSignature=rs;g.VS={dx_vs,sizeof dx_vs};g.PS={dx_ps,sizeof dx_ps};g.BlendState.RenderTarget[0].RenderTargetWriteMask=15;g.SampleMask=~0u;g.RasterizerState.FillMode=D3D12_FILL_MODE_SOLID;g.RasterizerState.CullMode=D3D12_CULL_MODE_NONE;g.RasterizerState.DepthBias=k;g.RasterizerState.DepthClipEnable=k&1;g.PrimitiveTopologyType=D3D12_PRIMITIVE_TOPOLOGY_TYPE_TRIANGLE;g.NumRenderTargets=1;g.RTVFormats[0]=DXGI_FORMAT_R32_UINT;g.SampleDesc.Count=1;ID3D12PipelineState*p;T(d->CreateGraphicsPipelineState(&g,P(p)));return p;};
 ID3D12PipelineState*pc;{D3D12_COMPUTE_PIPELINE_STATE_DESC g={};g.pRootSignature=rs;g.CS={dx_cs,sizeof dx_cs};T(d->CreateComputePipelineState(&g,P(pc)));}
 ID3D12PipelineState*pso=newpso(0);
 D3D12_INDIRECT_ARGUMENT_DESC ad[3]={};ad[0].Type=D3D12_INDIRECT_ARGUMENT_TYPE_CONSTANT;ad[0].Constant={1,0,1};ad[1].Type=D3D12_INDIRECT_ARGUMENT_TYPE_CONSTANT_BUFFER_VIEW;ad[1].ConstantBufferView.RootParameterIndex=0;ad[2].Type=D3D12_INDIRECT_ARGUMENT_TYPE_DRAW;
 #pragma pack(push,4)
 struct Arg{UINT i;UINT64 cb;D3D12_DRAW_ARGUMENTS a;};
 #pragma pack(pop)
 D3D12_COMMAND_SIGNATURE_DESC sd={sizeof(Arg),3,ad,0};ID3D12CommandSignature*sig;T(d->CreateCommandSignature(&sd,rs,P(sig)));
 ID3D12DescriptorHeap*hs,*hc,*hr;D3D12_DESCRIPTOR_HEAP_DESC dh={D3D12_DESCRIPTOR_HEAP_TYPE_CBV_SRV_UAV,N*TILES,D3D12_DESCRIPTOR_HEAP_FLAG_SHADER_VISIBLE,0};T(d->CreateDescriptorHeap(&dh,P(hs)));dh.Flags=D3D12_DESCRIPTOR_HEAP_FLAG_NONE;T(d->CreateDescriptorHeap(&dh,P(hc)));dh.Type=D3D12_DESCRIPTOR_HEAP_TYPE_RTV;dh.NumDescriptors=N;T(d->CreateDescriptorHeap(&dh,P(hr)));
 UINT inc=d->GetDescriptorHandleIncrementSize(D3D12_DESCRIPTOR_HEAP_TYPE_CBV_SRV_UAV),incr=d->GetDescriptorHandleIncrementSize(D3D12_DESCRIPTOR_HEAP_TYPE_RTV);
 for(int i=0;i<N;i++){auto&f=fr[i];f.copy.make(D3D12_COMMAND_LIST_TYPE_COPY);f.compute.make(D3D12_COMMAND_LIST_TYPE_COMPUTE);for(auto&g:f.gfx)g.make(D3D12_COMMAND_LIST_TYPE_DIRECT);f.end.make(D3D12_COMMAND_LIST_TYPE_DIRECT);
  f.up=buffer(TILES*4096,D3D12_HEAP_TYPE_UPLOAD);f.cb=buffer(TILES*256,D3D12_HEAP_TYPE_UPLOAD);f.args=buffer(TILES*sizeof(Arg),D3D12_HEAP_TYPE_UPLOAD);f.uav=buffer(TILES*4,D3D12_HEAP_TYPE_DEFAULT,D3D12_RESOURCE_FLAG_ALLOW_UNORDERED_ACCESS);f.back=buffer(256*4*256,D3D12_HEAP_TYPE_READBACK);
  T(f.up->Map(0,0,(void**)&f.upp));T(f.cb->Map(0,0,(void**)&f.cbp));T(f.args->Map(0,0,(void**)&f.argp));
  D3D12_HEAP_DESC h={TILES*65536,{D3D12_HEAP_TYPE_DEFAULT,(D3D12_CPU_PAGE_PROPERTY)0,(D3D12_MEMORY_POOL)0,1,1},0,D3D12_HEAP_FLAG_ALLOW_ONLY_NON_RT_DS_TEXTURES};T(d->CreateHeap(&h,P(f.heap)));
  D3D12_HEAP_PROPERTIES p={D3D12_HEAP_TYPE_DEFAULT,(D3D12_CPU_PAGE_PROPERTY)0,(D3D12_MEMORY_POOL)0,1,1};D3D12_RESOURCE_DESC r={D3D12_RESOURCE_DIMENSION_TEXTURE2D,0,256,256,1,1,DXGI_FORMAT_R32_UINT,{1,0},D3D12_TEXTURE_LAYOUT_UNKNOWN,D3D12_RESOURCE_FLAG_ALLOW_RENDER_TARGET};T(d->CreateCommittedResource(&p,D3D12_HEAP_FLAG_NONE,&r,D3D12_RESOURCE_STATE_RENDER_TARGET,0,P(f.rt)));
  auto hh=hr->GetCPUDescriptorHandleForHeapStart();hh.ptr+=i*incr;d->CreateRenderTargetView(f.rt,0,hh);}
 std::atomic<long> bad{0};UINT64 frame=0;LARGE_INTEGER q,t0,t1;QueryPerformanceFrequency(&q);QueryPerformanceCounter(&t0);
 auto check=[&](Frame&f){if(!f.f)return;unsigned*m;D3D12_RANGE rr={0,256*1024};T(f.back->Map(0,&rr,(void**)&m));UINT64 n=f.f;int said=0;
  for(int i=0;i<TILES;i++){unsigned want=((n*7+i)&255)+((n*13+i*3)&255)*256+((n+i)&255)*65536;for(int y=0;y<16;y++)for(int k=0;k<16;k++){unsigned got=m[(i/16*16+y)*256+i%16*16+k];if(got!=want){bad++;if(!said++)printf("WRONG frame %llu tile %d at %d,%d: %06x, should be %06x\n",n,i,k,y,got,want);}}}
  f.back->Unmap(0,0);for(auto*o:f.dead)o->Release();f.dead.clear();};
 auto wait=[&](UINT64 n){HANDLE e=CreateEventA(0,0,0,0);if(rng()&1){T(fg->SetEventOnCompletion(n,e));if(WaitForSingleObject(e,20000))puts("HUNG"),TerminateProcess(GetCurrentProcess(),2);}else while(fg->GetCompletedValue()<n)SwitchToThread();CloseHandle(e);};
 for(;;){QueryPerformanceCounter(&t1);if(double(t1.QuadPart-t0.QuadPart)/q.QuadPart>secs)break;frame++;int s=frame%N;auto&f=fr[s];if(f.f)wait(f.f);check(f);f.f=frame;UINT64 n=frame;
  bool placed=rng()&1,multi=rng()&1,ind=rng()&1,keep=rng()%4==0;if(rng()%4==0){ID3D12PipelineState*o=pso;std::thread([&]{pso=newpso(rng());}).join();f.dead.push_back(o);}
  std::vector<ID3D12Resource*>tx(TILES);f.copy.open();
  for(int i=0;i<TILES;i++){D3D12_RESOURCE_DESC r={D3D12_RESOURCE_DIMENSION_TEXTURE2D,0,4,4,1,1,DXGI_FORMAT_R8G8B8A8_UINT,{1,0},D3D12_TEXTURE_LAYOUT_UNKNOWN,D3D12_RESOURCE_FLAG_NONE};
   if(placed)T(d->CreatePlacedResource(f.heap,i*65536,&r,D3D12_RESOURCE_STATE_COPY_DEST,0,P(tx[i])));else{D3D12_HEAP_PROPERTIES p={D3D12_HEAP_TYPE_DEFAULT,(D3D12_CPU_PAGE_PROPERTY)0,(D3D12_MEMORY_POOL)0,1,1};T(d->CreateCommittedResource(&p,D3D12_HEAP_FLAG_NONE,&r,D3D12_RESOURCE_STATE_COPY_DEST,0,P(tx[i])));}
   f.dead.push_back(tx[i]);for(int y=0;y<4;y++)for(int k=0;k<4;k++)*(unsigned*)(f.upp+i*4096+y*256+k*4)=(n*7+i)&255;
   D3D12_TEXTURE_COPY_LOCATION a={tx[i],D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX},bb={f.up,D3D12_TEXTURE_COPY_TYPE_PLACED_FOOTPRINT};a.SubresourceIndex=0;bb.PlacedFootprint={(UINT64)i*4096,{DXGI_FORMAT_R8G8B8A8_UINT,4,4,1,256}};f.copy.l->CopyTextureRegion(&a,0,0,0,&bb,0);
   auto h=hc->GetCPUDescriptorHandleForHeapStart();h.ptr+=(s*TILES+i)*inc;d->CreateShaderResourceView(tx[i],0,h);}
  {auto a=hs->GetCPUDescriptorHandleForHeapStart(),e=hc->GetCPUDescriptorHandleForHeapStart();a.ptr+=s*TILES*inc;e.ptr+=s*TILES*inc;d->CopyDescriptorsSimple(TILES,a,e,D3D12_DESCRIPTOR_HEAP_TYPE_CBV_SRV_UAV);}
  T(f.copy.l->Close());ID3D12CommandList*l=f.copy.l;qx->ExecuteCommandLists(1,&l);T(qx->Signal(fx,n));
  f.compute.open();auto*k=f.compute.l;k->SetComputeRootSignature(rs);k->SetPipelineState(pc);UINT z[2]={0,(UINT)n};k->SetComputeRoot32BitConstants(1,2,z,0);k->SetComputeRootUnorderedAccessView(4,f.uav->GetGPUVirtualAddress());k->Dispatch(TILES/8,1,1);T(k->Close());
  if(rng()&1)T(qc->Wait(fx,n));l=k;qc->ExecuteCommandLists(1,&l);T(qc->Signal(fc,n));
  auto rtv=hr->GetCPUDescriptorHandleForHeapStart();rtv.ptr+=s*incr;
  auto rec=[&](int w){auto&g=f.gfx[w];g.open();auto*k=g.l;k->SetDescriptorHeaps(1,&hs);k->SetGraphicsRootSignature(rs);k->SetPipelineState(pso);k->OMSetRenderTargets(1,&rtv,0,0);
   if(!w&&!keep){float cl[4]={9,9,9,9};k->ClearRenderTargetView(rtv,cl,0,0);}
   k->IASetPrimitiveTopology(D3D_PRIMITIVE_TOPOLOGY_TRIANGLELIST);k->SetGraphicsRootShaderResourceView(3,f.uav->GetGPUVirtualAddress());
   for(int i=w*PER;i<(w+1)*PER;i++){*(UINT*)(f.cbp+i*256)=(n+i)&255;D3D12_VIEWPORT vp={float(i%16*16),float(i/16*16),16,16,0,1};D3D12_RECT sc={i%16*16,i/16*16,i%16*16+16,i/16*16+16};k->RSSetViewports(1,&vp);k->RSSetScissorRects(1,&sc);
    auto h=hs->GetGPUDescriptorHandleForHeapStart();h.ptr+=(s*TILES+i)*inc;k->SetGraphicsRootDescriptorTable(2,h);
    if(ind&&i%3==0){Arg a={(UINT)i,f.cb->GetGPUVirtualAddress()+i*256,{3,1,0,0}};memcpy(f.argp+i*sizeof(Arg),&a,sizeof a);k->ExecuteIndirect(sig,1,f.args,i*sizeof(Arg),0,0);}
    else{k->SetGraphicsRoot32BitConstant(1,i,0);k->SetGraphicsRootConstantBufferView(0,f.cb->GetGPUVirtualAddress()+i*256);k->DrawInstanced(3,1,0,0);}}
   T(k->Close());};
  std::vector<std::thread>th;for(int w=0;w<W;w++)th.emplace_back(rec,w);for(auto&t:th)t.join();
  f.end.open();auto*e=f.end.l;auto br=tr(f.rt,D3D12_RESOURCE_STATE_RENDER_TARGET,D3D12_RESOURCE_STATE_COPY_SOURCE);e->ResourceBarrier(1,&br);D3D12_TEXTURE_COPY_LOCATION a={f.back,D3D12_TEXTURE_COPY_TYPE_PLACED_FOOTPRINT},bb={f.rt,D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX};a.PlacedFootprint={0,{DXGI_FORMAT_R32_UINT,256,256,1,1024}};bb.SubresourceIndex=0;e->CopyTextureRegion(&a,0,0,0,&bb,0);br=tr(f.rt,D3D12_RESOURCE_STATE_COPY_SOURCE,D3D12_RESOURCE_STATE_RENDER_TARGET);e->ResourceBarrier(1,&br);T(e->Close());
  T(qg->Wait(fx,n));T(qg->Wait(fc,n));ID3D12CommandList*ls[W+1];for(int w=0;w<W;w++)ls[w]=f.gfx[w].l;ls[W]=e;
  if(multi)for(auto*&o:ls)qg->ExecuteCommandLists(1,&o);else qg->ExecuteCommandLists(W+1,ls);T(qg->Signal(fg,n));
 }
 wait(frame);for(auto&f:fr)check(f);
 printf("%s: %llu frames, %ld wrong pixels\n",bad?"BAD":"GOOD",frame,(long)bad);TerminateProcess(GetCurrentProcess(),bad?3:0);}
