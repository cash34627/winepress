// picture WIDTH HEIGHT SAMPLES NOISE OUT.ppm : the same street at any size, to judge an upscaler by.
// Large with many samples is the truth; small with a few is what a game would hand over.
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <algorithm>
#include <thread>
#include <vector>
struct C{float r,g,b;};static C mix(C a,C b,float t){return{a.r+(b.r-a.r)*t,a.g+(b.g-a.g)*t,a.b+(b.b-a.b)*t};}static C operator*(C a,float k){return{a.r*k,a.g*k,a.b*k};}
static float h(int x,int y){unsigned n=x*374761393u+y*668265263u;n=(n^(n>>13))*1274126177u;return((n^(n>>16))&65535)/65535.f;}
static float vn(float x,float y){int i=(int)floorf(x),j=(int)floorf(y);float a=x-i,b=y-j;a=a*a*(3-2*a);b=b*b*(3-2*b);return (h(i,j)*(1-a)+h(i+1,j)*a)*(1-b)+(h(i,j+1)*(1-a)+h(i+1,j+1)*a)*b;}
static float fbm(float x,float y,int o){float s=0,k=.5f;for(;o--;x=x*2.03f+7,y=y*2.03f+3,k*=.5f)s+=k*vn(x,y);return s;}
static const unsigned glyph[8]={0x7999f,0xf9f11,0xe9f9e,0x78c1e,0xf4444,0x9f999,0xf8e8f,0x69996}; // 4x5 dots each
static C at(float u,float v){ // u 0..1.6, v 0..1 downwards
 float sky=v/.55f;C c=mix({.32f,.45f,.7f},{.95f,.8f,.65f},std::min(1.f,sky));c=mix(c,{1,1,1},std::max(0.f,fbm(u*4,v*9,5)-.5f)*1.2f);
 if(v>.55f){float z=.12f/(v-.55f+1e-4f),x=(u-.8f)*z*6;float tile=((int)floorf(x)+(int)floorf(z*5))&1?.55f:.35f;float ex=x-floorf(x),ez=z*5-floorf(z*5);if(ex<.04f||ez<.06f)tile=.16f;tile*=.75f+.5f*fbm(x*6,z*30,4);c=mix({tile,tile*.95f,tile*.88f},c,std::min(1.f,z*.06f));}
 for(int k=0;k<6;k++){float x0=k<3?k*.2f:1.02f+(k-3)*.2f,w=.17f,top=.14f+.07f*h(k,3);if(u>x0&&u<x0+w&&v>top&&v<.66f){float x=(u-x0)/w,y=(v-top)/.5f;C wall=mix({.5f,.33f,.26f},{.62f,.58f,.5f},h(k,1));float bx=x*14+(((int)floorf(y*40))&1)*.5f,by=y*40;wall=wall*(.8f+.35f*fbm(u*90,v*90,4));if(bx-floorf(bx)<.08f||by-floorf(by)<.14f)wall=wall*.6f;
   float wx=x*4,wy=y*6;float fx=wx-floorf(wx),fy=wy-floorf(wy);if(fx>.25f&&fx<.75f&&fy>.2f&&fy<.8f){bool lit=h((int)wx+k*9,(int)wy)>.6f;wall=lit?C{1,.86f,.5f}:C{.1f,.13f,.18f};if(fabsf(fx-.5f)<.02f||fabsf(fy-.5f)<.02f)wall={.8f,.8f,.78f};}c=wall;}}
 for(int k=0;k<5;k++){float y=.08f+.02f*k+.05f*(u-.8f)*(u-.8f)*(1+k*.3f);if(fabsf(v-y)<.0007f)c={.05f,.05f,.06f};} // wires, about one small pixel
 {float dx=u-.8f,dy=v-.42f,r=sqrtf(dx*dx+dy*dy);if(r<.16f){float a=atan2f(dy,dx)*36/6.2831853f;c=r<.02f||a-floorf(a)<.5f?C{.92f,.9f,.86f}:C{.72f,.1f,.12f};}else if(r<.17f)c={.1f,.1f,.1f};} // a wheel of 36 spokes
 for(int l=0;l<4;l++){float s=.0016f*(1+l*.6f),y0=.72f+l*.05f,x0=.12f;float gx=(u-x0)/(s*5),gy=(v-y0)/s;if(gx>=0&&gx<40&&gy>=0&&gy<5){int i=(int)gx,px=(int)((gx-i)*5),py=(int)gy;if(px<4&&glyph[(i*5+l)&7]>>(19-(py*4+px))&1)c={1,1,.95f};}}
 return c;}
int main(int n,char**a){int W=atoi(a[1]),H=atoi(a[2]),S=atoi(a[3]);float noise=atof(a[4]);std::vector<unsigned char>p(W*H*3);std::vector<std::thread>t;int T=std::max(1u,std::thread::hardware_concurrency());
 for(int k=0;k<T;k++)t.emplace_back([&,k]{for(int y=k;y<H;y+=T)for(int x=0;x<W;x++){C s{};for(int j=0;j<S;j++)for(int i=0;i<S;i++){C c=at((x+(i+.5f)/S)/H,(y+(j+.5f)/S)/H);s.r+=c.r;s.g+=c.g;s.b+=c.b;}float q[3]={s.r,s.g,s.b},g=noise*((h(x+77,y)+h(x,y+99)+h(x+5,y+5))/1.5f-1);for(int i=0;i<3;i++)p[(y*W+x)*3+i]=(unsigned char)std::clamp(255*powf(std::clamp(q[i]/(S*S),0.f,1.f),1/1.2f)+g+.5f,0.f,255.f);}});
 for(auto&x:t)x.join();FILE*f=fopen(a[5],"wb");fprintf(f,"P6 %d %d 255\n",W,H);fwrite(p.data(),1,p.size(),f);fclose(f);}
