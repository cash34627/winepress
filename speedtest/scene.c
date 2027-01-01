/* Winepress's own test scene, to measure how fast each graphics translator is on
   this Mac. It draws into memory, so nothing appears on the screen, in two parts:
   few objects with many pixels (the graphics chip's work) and many small objects
   (the processor's work, which is where translators differ). It ends with one
   small picture whose checksum tells whether two engines draw the same. */
#define COBJMACROS
#include <windows.h>
#include <d3d11.h>
#include <stdio.h>
#include <math.h>
#include <string.h>
#include "code.h"
#define AHEAD 3
static ID3D11Device*dev;static ID3D11DeviceContext*x;static ID3D11VertexShader*vs;static ID3D11PixelShader*ps;static ID3D11Buffer*cb;static ID3D11RasterizerState*rs;
typedef struct{int w,h;ID3D11Texture2D*color,*depth;ID3D11RenderTargetView*rt;ID3D11DepthStencilView*dv;}Target;
static int fail(const char*what,HRESULT h){printf("SCENE failed %s %08lx\n",what,h);fflush(stdout);return 1;}
static double seconds(void){static LARGE_INTEGER f,t0;LARGE_INTEGER t;if(!f.QuadPart){QueryPerformanceFrequency(&f);QueryPerformanceCounter(&t0);}QueryPerformanceCounter(&t);return(double)(t.QuadPart-t0.QuadPart)/f.QuadPart;}
static HRESULT target(Target*t,int w,int h){
  HRESULT r;D3D11_TEXTURE2D_DESC d={0};d.Width=t->w=w;d.Height=t->h=h;d.MipLevels=d.ArraySize=1;d.SampleDesc.Count=1;
  d.Format=DXGI_FORMAT_R8G8B8A8_UNORM;d.BindFlags=D3D11_BIND_RENDER_TARGET;
  if(FAILED(r=ID3D11Device_CreateTexture2D(dev,&d,0,&t->color)))return r;
  if(FAILED(r=ID3D11Device_CreateRenderTargetView(dev,(ID3D11Resource*)t->color,0,&t->rt)))return r;
  d.Format=DXGI_FORMAT_D32_FLOAT;d.BindFlags=D3D11_BIND_DEPTH_STENCIL;
  if(FAILED(r=ID3D11Device_CreateTexture2D(dev,&d,0,&t->depth)))return r;
  return ID3D11Device_CreateDepthStencilView(dev,(ID3D11Resource*)t->depth,0,&t->dv);}
static void place(float*v,int i,double now,float turn){unsigned r=i*2654435761u;v[0]=(float)(i%40-20)*4;v[1]=0;v[2]=(float)((i/40)%60-19)*4;v[3]=0.6f+(r>>24)/70.0f;v[4]=2+(float)sin(now*0.7)*0.6f;v[5]=(float)fmod(now,4)*3-30;v[6]=(float)cos(turn);v[7]=(float)sin(turn);}
static void draw(Target*t,int objects,double now){
  float sky[4]={0.62f,0.72f,0.86f,1};D3D11_VIEWPORT vp={0,0,t->w,t->h,0,1};
  ID3D11DeviceContext_ClearRenderTargetView(x,t->rt,sky);ID3D11DeviceContext_ClearDepthStencilView(x,t->dv,D3D11_CLEAR_DEPTH,1,0);
  ID3D11DeviceContext_OMSetRenderTargets(x,1,&t->rt,t->dv);ID3D11DeviceContext_RSSetViewports(x,1,&vp);ID3D11DeviceContext_RSSetState(x,rs);
  ID3D11DeviceContext_IASetPrimitiveTopology(x,D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);ID3D11DeviceContext_VSSetShader(x,vs,0,0);ID3D11DeviceContext_PSSetShader(x,ps,0,0);ID3D11DeviceContext_VSSetConstantBuffers(x,0,1,&cb);
  float turn=(float)sin(now*0.4)*0.9f;
  for(int i=0;i<objects;i++){D3D11_MAPPED_SUBRESOURCE ms;if(FAILED(ID3D11DeviceContext_Map(x,(ID3D11Resource*)cb,0,D3D11_MAP_WRITE_DISCARD,0,&ms)))return;
    place(ms.pData,i,now,turn);
    ID3D11DeviceContext_Unmap(x,(ID3D11Resource*)cb,0);ID3D11DeviceContext_Draw(x,36,0);}}
/* Frames per second with at most AHEAD frames under way: the middle one of three
   short measurements in a row, so that a hiccup elsewhere on the Mac spoils nothing. */
static double measure(Target*t,int objects,double warm,double lasting){
  D3D11_QUERY_DESC qd={D3D11_QUERY_EVENT,0};ID3D11Query*q[AHEAD];int used[AHEAD]={0},frames=0,part=0;double rate[3],began=0,start=seconds(),now;
  for(int i=0;i<AHEAD;i++)if(FAILED(ID3D11Device_CreateQuery(dev,&qd,&q[i])))return 0;
  for(int n=0;;n++){int s=n%AHEAD;BOOL done=FALSE;
    while(used[s]){HRESULT h=ID3D11DeviceContext_GetData(x,(ID3D11Asynchronous*)q[s],&done,sizeof done,0);if(FAILED(h))return 0;if(h==S_OK&&done)break;if(seconds()-start>20)return 0;SwitchToThread();}
    now=seconds()-start;if(!began){if(now>=warm&&n>AHEAD)began=now;}else frames++;
    if(began&&now-began>=lasting/2){rate[part++]=frames/(now-began);began=now;frames=0;if(part==3)break;}
    draw(t,objects,now);ID3D11DeviceContext_End(x,(ID3D11Asynchronous*)q[s]);ID3D11DeviceContext_Flush(x);used[s]=1;}
  for(int i=0;i<AHEAD;i++)ID3D11Query_Release(q[i]);
  double a=rate[0],b=rate[1],c=rate[2];return a>b?(b>c?b:a>c?c:a):(a>c?a:b>c?c:b);}
static HRESULT picture(unsigned*sum,int*colors){
  Target t;HRESULT h;ID3D11Texture2D*out;D3D11_MAPPED_SUBRESOURCE m;D3D11_TEXTURE2D_DESC d;unsigned last=0;
  if(FAILED(h=target(&t,320,200)))return h;
  draw(&t,1500,1.5);ID3D11Texture2D_GetDesc(t.color,&d);d.BindFlags=0;d.Usage=D3D11_USAGE_STAGING;d.CPUAccessFlags=D3D11_CPU_ACCESS_READ;
  if(FAILED(h=ID3D11Device_CreateTexture2D(dev,&d,0,&out)))return h;
  ID3D11DeviceContext_CopyResource(x,(ID3D11Resource*)out,(ID3D11Resource*)t.color);
  if(FAILED(h=ID3D11DeviceContext_Map(x,(ID3D11Resource*)out,0,D3D11_MAP_READ,0,&m)))return h;
  *sum=2166136261u;*colors=0;
  for(int y=0;y<t.h;y++){unsigned*row=(unsigned*)((char*)m.pData+y*m.RowPitch);for(int i=0;i<t.w;i++){*sum=(*sum^row[i])*16777619u;if(row[i]!=last){++*colors;last=row[i];}}}
  ID3D11DeviceContext_Unmap(x,(ID3D11Resource*)out,0);return S_OK;}
#include "scene12.h"
int WINAPI WinMain(HINSTANCE inst,HINSTANCE p,LPSTR cmd,int show){
  int ms=900,few=300,many=6000;sscanf(cmd,"%d %d %d",&ms,&few,&many);if(strstr(cmd,"dx12"))return twelve(ms,few,many);
  D3D_FEATURE_LEVEL want=D3D_FEATURE_LEVEL_11_0;HRESULT h;Target big,small;unsigned sum;int colors;
  if(FAILED(h=D3D11CreateDevice(0,D3D_DRIVER_TYPE_HARDWARE,0,0,&want,1,D3D11_SDK_VERSION,&dev,0,&x)))return fail("device",h);
  if(FAILED(h=target(&big,2560,1600))||FAILED(h=target(&small,1280,800)))return fail("picture memory",h);
  if(FAILED(h=ID3D11Device_CreateVertexShader(dev,code_vs,sizeof code_vs,0,&vs)))return fail("vertex shader",h);
  if(FAILED(h=ID3D11Device_CreatePixelShader(dev,code_ps,sizeof code_ps,0,&ps)))return fail("pixel shader",h);
  D3D11_BUFFER_DESC bd={32,D3D11_USAGE_DYNAMIC,D3D11_BIND_CONSTANT_BUFFER,D3D11_CPU_ACCESS_WRITE,0,0};
  if(FAILED(h=ID3D11Device_CreateBuffer(dev,&bd,0,&cb)))return fail("buffer",h);
  D3D11_RASTERIZER_DESC rd={0};rd.FillMode=D3D11_FILL_SOLID;rd.CullMode=D3D11_CULL_NONE;rd.DepthClipEnable=TRUE;ID3D11Device_CreateRasterizerState(dev,&rd,&rs);
  if(FAILED(h=picture(&sum,&colors)))return fail("reading back",h);
  printf("PICTURE %08x %d\n",sum,colors);fflush(stdout);
  double pixels=measure(&big,few,0.3,ms/1000.0),objects=measure(&small,many,0.3,ms/1000.0);
  if(pixels<=0||objects<=0)return fail("drawing",E_FAIL);
  printf("SCENE %d fps, pixels %d, objects %d\n",(int)(2/(1/pixels+1/objects)+0.5),(int)(pixels+0.5),(int)(objects+0.5));fflush(stdout);
  /* Ending here and now: some translators wait on their way out. */
  TerminateProcess(GetCurrentProcess(),0);return 0;}
