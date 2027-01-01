/* The same scene and the same measurements with DirectX 12: see scene.c. */
#include <d3d12.h>
static ID3D12Device*d12;static ID3D12CommandQueue*q12;static ID3D12RootSignature*root;static ID3D12PipelineState*pso;
static ID3D12Fence*fence;static ID3D12CommandAllocator*al[AHEAD];static ID3D12GraphicsCommandList*cl;static ID3D12Resource*ring[AHEAD];static char*at[AHEAD];
static ID3D12DescriptorHeap*rts,*dss;static UINT64 told;
#define SLOT 256
typedef struct{int w,h,n;ID3D12Resource*color,*depth;D3D12_CPU_DESCRIPTOR_HANDLE rt,dv;}Target12;
static HRESULT memory12(D3D12_HEAP_TYPE type,D3D12_RESOURCE_DESC*d,D3D12_RESOURCE_STATES s,D3D12_CLEAR_VALUE*c,ID3D12Resource**out){
  D3D12_HEAP_PROPERTIES p={type,0,0,1,1};return ID3D12Device_CreateCommittedResource(d12,&p,0,d,s,c,&IID_ID3D12Resource,(void**)out);}
static D3D12_RESOURCE_DESC buffer12(UINT64 size){D3D12_RESOURCE_DESC d={D3D12_RESOURCE_DIMENSION_BUFFER,0,size,1,1,1,DXGI_FORMAT_UNKNOWN,{1,0},D3D12_TEXTURE_LAYOUT_ROW_MAJOR,0};return d;}
static HRESULT target12(Target12*t,int w,int h,int n){
  HRESULT r;D3D12_RESOURCE_DESC d={D3D12_RESOURCE_DIMENSION_TEXTURE2D,0,w,h,1,1,DXGI_FORMAT_R8G8B8A8_UNORM,{1,0},0,D3D12_RESOURCE_FLAG_ALLOW_RENDER_TARGET};
  D3D12_CLEAR_VALUE c={DXGI_FORMAT_R8G8B8A8_UNORM,{{0.62f,0.72f,0.86f,1}}};t->w=w;t->h=h;t->n=n;
  if(FAILED(r=memory12(D3D12_HEAP_TYPE_DEFAULT,&d,D3D12_RESOURCE_STATE_RENDER_TARGET,&c,&t->color)))return r;
  d.Format=DXGI_FORMAT_D32_FLOAT;d.Flags=D3D12_RESOURCE_FLAG_ALLOW_DEPTH_STENCIL;c.Format=d.Format;c.DepthStencil.Depth=1;c.DepthStencil.Stencil=0;
  if(FAILED(r=memory12(D3D12_HEAP_TYPE_DEFAULT,&d,D3D12_RESOURCE_STATE_DEPTH_WRITE,&c,&t->depth)))return r;
  rts->lpVtbl->GetCPUDescriptorHandleForHeapStart(rts,&t->rt);t->rt.ptr+=n*ID3D12Device_GetDescriptorHandleIncrementSize(d12,D3D12_DESCRIPTOR_HEAP_TYPE_RTV);
  dss->lpVtbl->GetCPUDescriptorHandleForHeapStart(dss,&t->dv);t->dv.ptr+=n*ID3D12Device_GetDescriptorHandleIncrementSize(d12,D3D12_DESCRIPTOR_HEAP_TYPE_DSV);
  ID3D12Device_CreateRenderTargetView(d12,t->color,0,t->rt);ID3D12Device_CreateDepthStencilView(d12,t->depth,0,t->dv);return S_OK;}
static HRESULT open12(int s){HRESULT h=ID3D12CommandAllocator_Reset(al[s]);return FAILED(h)?h:ID3D12GraphicsCommandList_Reset(cl,al[s],pso);}
static HRESULT send12(void){HRESULT h=ID3D12GraphicsCommandList_Close(cl);ID3D12CommandList*l=(ID3D12CommandList*)cl;if(FAILED(h))return h;
  ID3D12CommandQueue_ExecuteCommandLists(q12,1,&l);return ID3D12CommandQueue_Signal(q12,fence,++told);}
static BOOL wait12(UINT64 v){double start=seconds();while(ID3D12Fence_GetCompletedValue(fence)<v){if(seconds()-start>20)return FALSE;SwitchToThread();}return ID3D12Fence_GetCompletedValue(fence)!=~(UINT64)0;}
static void draw12(Target12*t,int s,int objects,double now){
  float sky[4]={0.62f,0.72f,0.86f,1};D3D12_VIEWPORT vp={0,0,t->w,t->h,0,1};D3D12_RECT all={0,0,t->w,t->h};float turn=(float)sin(now*0.4)*0.9f;
  ID3D12GraphicsCommandList_ClearRenderTargetView(cl,t->rt,sky,0,0);ID3D12GraphicsCommandList_ClearDepthStencilView(cl,t->dv,D3D12_CLEAR_FLAG_DEPTH,1,0,0,0);
  ID3D12GraphicsCommandList_OMSetRenderTargets(cl,1,&t->rt,FALSE,&t->dv);ID3D12GraphicsCommandList_RSSetViewports(cl,1,&vp);ID3D12GraphicsCommandList_RSSetScissorRects(cl,1,&all);
  ID3D12GraphicsCommandList_SetGraphicsRootSignature(cl,root);ID3D12GraphicsCommandList_IASetPrimitiveTopology(cl,D3D_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
  D3D12_GPU_VIRTUAL_ADDRESS from=ID3D12Resource_GetGPUVirtualAddress(ring[s]);
  for(int i=0;i<objects;i++){place((float*)(at[s]+i*SLOT),i,now,turn);ID3D12GraphicsCommandList_SetGraphicsRootConstantBufferView(cl,0,from+i*SLOT);ID3D12GraphicsCommandList_DrawInstanced(cl,36,1,0,0);}}
static double measure12(Target12*t,int objects,double warm,double lasting){
  UINT64 used[AHEAD]={0};int frames=0,part=0;double rate[3],began=0,start=seconds(),now;
  for(int n=0;;n++){int s=n%AHEAD;if(used[s]&&!wait12(used[s]))return 0;
    now=seconds()-start;if(!began){if(now>=warm&&n>AHEAD)began=now;}else frames++;
    if(began&&now-began>=lasting/2){rate[part++]=frames/(now-began);began=now;frames=0;if(part==3)break;}
    if(FAILED(open12(s)))return 0;draw12(t,s,objects,now);if(FAILED(send12()))return 0;used[s]=told;}
  if(!wait12(told))return 0;
  double a=rate[0],b=rate[1],c=rate[2];return a>b?(b>c?b:a>c?c:a):(a>c?a:b>c?c:b);}
static HRESULT picture12(unsigned*sum,int*colors){
  Target12 t;HRESULT h;ID3D12Resource*out;unsigned last=0;char*data;const int pitch=320*4;
  D3D12_RESOURCE_DESC d=buffer12(pitch*200);D3D12_RANGE none={0,0};
  if(FAILED(h=target12(&t,320,200,2))||FAILED(h=memory12(D3D12_HEAP_TYPE_READBACK,&d,D3D12_RESOURCE_STATE_COPY_DEST,0,&out))||FAILED(h=open12(0)))return h;
  draw12(&t,0,1500,1.5);
  D3D12_RESOURCE_BARRIER b={D3D12_RESOURCE_BARRIER_TYPE_TRANSITION,0,{{t.color,0,D3D12_RESOURCE_STATE_RENDER_TARGET,D3D12_RESOURCE_STATE_COPY_SOURCE}}};ID3D12GraphicsCommandList_ResourceBarrier(cl,1,&b);
  D3D12_TEXTURE_COPY_LOCATION to={out,D3D12_TEXTURE_COPY_TYPE_PLACED_FOOTPRINT},src={t.color,D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX};
  D3D12_PLACED_SUBRESOURCE_FOOTPRINT foot={0,{DXGI_FORMAT_R8G8B8A8_UNORM,320,200,1,pitch}};to.PlacedFootprint=foot;src.SubresourceIndex=0;
  ID3D12GraphicsCommandList_CopyTextureRegion(cl,&to,0,0,0,&src,0);
  if(FAILED(h=send12()))return h;
  if(!wait12(told))return E_FAIL;
  if(FAILED(h=ID3D12Resource_Map(out,0,0,(void**)&data)))return h;
  *sum=2166136261u;*colors=0;
  for(int y=0;y<t.h;y++){unsigned*row=(unsigned*)(data+y*pitch);for(int i=0;i<t.w;i++){*sum=(*sum^row[i])*16777619u;if(row[i]!=last){++*colors;last=row[i];}}}
  ID3D12Resource_Unmap(out,0,&none);return S_OK;}
static int twelve(int ms,int few,int many){
  HMODULE dll=LoadLibraryA("d3d12.dll");PFN_D3D12_CREATE_DEVICE make=dll?(void*)GetProcAddress(dll,"D3D12CreateDevice"):0;PFN_D3D12_SERIALIZE_ROOT_SIGNATURE write=dll?(void*)GetProcAddress(dll,"D3D12SerializeRootSignature"):0;
  HRESULT h;Target12 big,small;unsigned sum;int colors;ID3DBlob*blob=0,*why=0;
  if(!make||!write)return fail("no DirectX 12",E_NOTIMPL);
  if(FAILED(h=make(0,D3D_FEATURE_LEVEL_11_0,&IID_ID3D12Device,(void**)&d12)))return fail("device",h);
  D3D12_COMMAND_QUEUE_DESC qd={D3D12_COMMAND_LIST_TYPE_DIRECT,0,0,0};
  if(FAILED(h=ID3D12Device_CreateCommandQueue(d12,&qd,&IID_ID3D12CommandQueue,(void**)&q12))||FAILED(h=ID3D12Device_CreateFence(d12,0,0,&IID_ID3D12Fence,(void**)&fence)))return fail("queue",h);
  D3D12_DESCRIPTOR_HEAP_DESC hd={D3D12_DESCRIPTOR_HEAP_TYPE_RTV,4,0,0};
  if(FAILED(h=ID3D12Device_CreateDescriptorHeap(d12,&hd,&IID_ID3D12DescriptorHeap,(void**)&rts)))return fail("descriptors",h);
  hd.Type=D3D12_DESCRIPTOR_HEAP_TYPE_DSV;if(FAILED(h=ID3D12Device_CreateDescriptorHeap(d12,&hd,&IID_ID3D12DescriptorHeap,(void**)&dss)))return fail("descriptors",h);
  if(FAILED(h=target12(&big,2560,1600,0))||FAILED(h=target12(&small,1280,800,1)))return fail("picture memory",h);
  D3D12_ROOT_PARAMETER par={D3D12_ROOT_PARAMETER_TYPE_CBV};par.Descriptor.ShaderRegister=0;par.Descriptor.RegisterSpace=0;par.ShaderVisibility=D3D12_SHADER_VISIBILITY_ALL;
  D3D12_ROOT_SIGNATURE_DESC rd={1,&par,0,0,0};
  if(FAILED(h=write(&rd,D3D_ROOT_SIGNATURE_VERSION_1,&blob,&why))||FAILED(h=ID3D12Device_CreateRootSignature(d12,0,ID3D10Blob_GetBufferPointer(blob),ID3D10Blob_GetBufferSize(blob),&IID_ID3D12RootSignature,(void**)&root)))return fail("root signature",h);
  D3D12_GRAPHICS_PIPELINE_STATE_DESC pd;memset(&pd,0,sizeof pd);pd.pRootSignature=root;pd.VS.pShaderBytecode=code_vs;pd.VS.BytecodeLength=sizeof code_vs;pd.PS.pShaderBytecode=code_ps;pd.PS.BytecodeLength=sizeof code_ps;
  pd.BlendState.RenderTarget[0].RenderTargetWriteMask=15;pd.SampleMask=~0u;pd.RasterizerState.FillMode=D3D12_FILL_MODE_SOLID;pd.RasterizerState.CullMode=D3D12_CULL_MODE_NONE;pd.RasterizerState.DepthClipEnable=TRUE;
  pd.DepthStencilState.DepthEnable=TRUE;pd.DepthStencilState.DepthWriteMask=D3D12_DEPTH_WRITE_MASK_ALL;pd.DepthStencilState.DepthFunc=D3D12_COMPARISON_FUNC_LESS;
  pd.PrimitiveTopologyType=D3D12_PRIMITIVE_TOPOLOGY_TYPE_TRIANGLE;pd.NumRenderTargets=1;pd.RTVFormats[0]=DXGI_FORMAT_R8G8B8A8_UNORM;pd.DSVFormat=DXGI_FORMAT_D32_FLOAT;pd.SampleDesc.Count=1;
  if(FAILED(h=ID3D12Device_CreateGraphicsPipelineState(d12,&pd,&IID_ID3D12PipelineState,(void**)&pso)))return fail("shaders",h);
  D3D12_RESOURCE_DESC bd=buffer12((UINT64)(many>1500?many:1500)*SLOT);
  for(int i=0;i<AHEAD;i++)if(FAILED(h=ID3D12Device_CreateCommandAllocator(d12,D3D12_COMMAND_LIST_TYPE_DIRECT,&IID_ID3D12CommandAllocator,(void**)&al[i]))||FAILED(h=memory12(D3D12_HEAP_TYPE_UPLOAD,&bd,D3D12_RESOURCE_STATE_GENERIC_READ,0,&ring[i]))||FAILED(h=ID3D12Resource_Map(ring[i],0,0,(void**)&at[i])))return fail("memory",h);
  if(FAILED(h=ID3D12Device_CreateCommandList(d12,0,D3D12_COMMAND_LIST_TYPE_DIRECT,al[0],pso,&IID_ID3D12GraphicsCommandList,(void**)&cl)))return fail("command list",h);
  ID3D12GraphicsCommandList_Close(cl);
  if(FAILED(h=picture12(&sum,&colors)))return fail("reading back",h);
  printf("PICTURE %08x %d\n",sum,colors);fflush(stdout);
  double pixels=measure12(&big,few,0.3,ms/1000.0),objects=measure12(&small,many,0.3,ms/1000.0);
  if(pixels<=0||objects<=0)return fail("drawing",E_FAIL);
  printf("SCENE %d fps, pixels %d, objects %d\n",(int)(2/(1/pixels+1/objects)+0.5),(int)(pixels+0.5),(int)(objects+0.5));fflush(stdout);
  TerminateProcess(GetCurrentProcess(),0);return 0;}
