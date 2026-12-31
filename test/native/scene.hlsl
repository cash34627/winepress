// Shaders of the test frame, shaped like an Unreal Engine 4 deferred frame.
cbuffer View:register(b0){float4x4 vp;float4 cam;float4 res;float4 jit;float4 lightdir;float4 misc;};
cbuffer Prim:register(b1){float4x4 world;float4 bounds;float4 custom;};
cbuffer Mat:register(b2){float4 m[8];};
struct VI{float3 p:ATTRIBUTE0;float4 tx:ATTRIBUTE1;float4 tz:ATTRIBUTE2;float2 uv:ATTRIBUTE3;};
struct VO{float4 tx:TEXCOORD0;float4 tz:TEXCOORD1;float2 uv:TEXCOORD2;float3 wp:TEXCOORD3;float4 p:SV_Position;};
VO basevs(VI i){VO o;float4 w=mul(world,float4(i.p,1));o.p=mul(vp,w);o.wp=w.xyz;o.tx=float4(normalize(mul((float3x3)world,i.tx.xyz*2-1)),0);o.tz=float4(normalize(mul((float3x3)world,i.tz.xyz*2-1)),i.tz.w);o.uv=i.uv*m[0].xy+m[0].zw;return o;}
float4 depthvs(float3 p:ATTRIBUTE0):SV_Position{return mul(vp,mul(world,float4(p,1)));}
Texture2D T0:register(t0);Texture2D T1:register(t1);Texture2D T2:register(t2);Texture2D T3:register(t3);Texture2D T4:register(t4);Texture2D T5:register(t5);
SamplerState SA:register(s0);SamplerState SP:register(s1);SamplerComparisonState SC:register(s2);
struct GB{float4 c:SV_Target0;float4 a:SV_Target1;float4 b:SV_Target2;float4 d:SV_Target3;float4 e:SV_Target4;float2 v:SV_Target5;};
GB basecommon(VO i){GB o;float2 uv=i.uv;float4 n0=T1.Sample(SA,uv);float2 nx=n0.xy*2-1;float3 n=float3(nx,sqrt(saturate(1-dot(nx,nx))));
 float2 nd=T3.Sample(SA,uv*m[1].x).xy*2-1;n=normalize(n+float3(nd*m[1].y,0));
 float3 N=normalize(i.tz.xyz),X=normalize(i.tx.xyz),Y=cross(N,X)*i.tz.w;float3 wn=normalize(n.x*X+n.y*Y+n.z*N);
 float4 base=T0.Sample(SA,uv);float4 orm=T2.Sample(SA,uv);float3 det=T4.Sample(SA,uv*m[1].z).rgb;base.rgb*=lerp(1,det*2,m[1].w);
 float mask=saturate(dot(wn,float3(0,0,1))*m[2].x+m[2].y);float3 dust=pow(abs(T5.Sample(SA,i.wp.xy*m[2].z).rgb),m[2].w+1);base.rgb=lerp(base.rgb,dust,mask*m[3].x);
 float rough=lerp(m[3].y,m[3].z,orm.g);float3 V=normalize(cam.xyz-i.wp);float fr=pow(1-saturate(dot(wn,V)),5);
 float3 em=base.rgb*fr*m[4].rgb+saturate(sin(misc.x*3+i.wp.z*0.01))*m[5].rgb*orm.a;
 float3 amb=lerp(float3(.03,.035,.05),float3(.1,.09,.08),wn.z*.5+.5)*base.rgb*orm.r;
 o.c=float4(em+amb,0);o.a=float4(wn*.5+.5,1);o.b=float4(orm.b,.5,rough,1/3.0);o.d=float4(sqrt(saturate(base.rgb)),orm.r);o.e=custom;o.v=i.p.xy*res.zw+jit.xy*.01;return o;}
[earlydepthstencil] GB baseps(VO i){return basecommon(i);}
GB maskedps(VO i){GB o=basecommon(i);clip(T0.Sample(SA,i.uv).a-.33);return o;}
void maskps(float4 p:SV_Position,float2 uv:TEXCOORD2){clip(T0.Sample(SA,uv).a-.33);}
struct Q{float4 p:SV_Position;float2 uv:TEXCOORD0;};
Q fullvs(uint id:SV_VertexID){Q o;o.uv=float2((id<<1)&2,id&2);o.p=float4(o.uv*float2(2,-2)+float2(-1,1),0,1);return o;}
Texture2D<float> D0:register(t6);
float4 hzbps(Q i):SV_Target{float4 g=T0.Gather(SP,i.uv);return max(max(g.x,g.y),max(g.z,g.w));}
float4 hzb0ps(Q i):SV_Target{return D0.SampleLevel(SP,i.uv,0);}
float3 wpos(float2 uv,float d){float z=1/(d+1e-4);return cam.xyz+float3((uv*2-1)*float2(1.6,-1)*z,z);}
float aops(Q i):SV_Target{float d=D0.SampleLevel(SP,i.uv,0);float3 P=wpos(i.uv,d);float3 N=normalize(T0.SampleLevel(SP,i.uv,0).xyz*2-1);float occ=0;float rnd=frac(52.98*frac(dot(i.p.xy,float2(.0671,.00584))));
 [loop]for(int k=0;k<8;k++){float a=(k+rnd)*2.39996;float r=(k+1)*.004;float2 u=i.uv+float2(cos(a),sin(a))*r;float3 S=wpos(u,D0.SampleLevel(SP,u,0))-P;float l=length(S)+1e-3;occ+=saturate(dot(S/l,N)-.1)*saturate(1-l*.05);}
 return saturate(1-occ/8*1.6);}
float3 brdf(float3 N,float3 V,float3 L,float3 alb,float r,float s){float3 H=normalize(V+L);float nl=saturate(dot(N,L)),nh=saturate(dot(N,H)),nv=saturate(abs(dot(N,V))+1e-5),vh=saturate(dot(V,H));float a=r*r,a2=a*a;float d=(nh*a2-nh)*nh+1;float D=a2/(3.14159*d*d+1e-6);float vv=nl*(nv*(1-a)+a),vl=nv*(nl*(1-a)+a);float Vis=.5/(vv+vl+1e-5);float F=s*.08+(1-s*.08)*pow(1-vh,5);return (alb/3.14159+D*Vis*F)*nl;}
Texture2D ShadowT:register(t7);
float shadow(float3 P){float s=0;float2 b=P.xy*.02+.5;[unroll]for(int y=0;y<3;y++)[unroll]for(int x=0;x<3;x++)s+=ShadowT.SampleCmpLevelZero(SC,b+float2(x-1,y-1)/2048,.4+P.z*.001);return s/9;}
struct LI{float4 pr;float4 col;};StructuredBuffer<LI> Lights:register(t8);Buffer<uint> Grid:register(t9);
float4 lightps(Q i):SV_Target{float d=D0.SampleLevel(SP,i.uv,0);if(d<=0)return float4(lerp(float3(.05,.08,.14),float3(.2,.16,.12),i.uv.y),0);
 float3 P=wpos(i.uv,d);float3 N=normalize(T0.SampleLevel(SP,i.uv,0).xyz*2-1);float4 orm=T1.SampleLevel(SP,i.uv,0);float4 alb=T2.SampleLevel(SP,i.uv,0);alb.rgb*=alb.rgb;float ao=T3.SampleLevel(SA,i.uv,0).x;float3 V=normalize(cam.xyz-P);
 float3 c=brdf(N,V,lightdir.xyz,alb.rgb,orm.z,orm.y)*3*shadow(P);uint2 tile=uint2(i.p.xy)/64;uint cell=(tile.y*32+tile.x)*16;uint n=min(Grid[cell],15);
 [loop]for(uint k=0;k<n;k++){LI l=Lights[Grid[cell+1+k]];float3 D=l.pr.xyz-P;float dd=dot(D,D);float at=saturate(1-dd*l.pr.w);at*=at/(dd+1);if(at>0)c+=brdf(N,V,D*rsqrt(dd),alb.rgb,orm.z,orm.y)*l.col.rgb*at;}
 return float4(c*ao,0);}
float4 localps(Q i):SV_Target{float d=D0.SampleLevel(SP,i.uv,0);float3 P=wpos(i.uv,d);float3 N=normalize(T0.SampleLevel(SP,i.uv,0).xyz*2-1);float4 orm=T1.SampleLevel(SP,i.uv,0);float4 alb=T2.SampleLevel(SP,i.uv,0);float3 V=normalize(cam.xyz-P);float3 D=m[0].xyz-P;float dd=dot(D,D);float at=saturate(1-dd*m[0].w);return float4(brdf(N,V,D*rsqrt(dd+1e-4),alb.rgb,orm.z,orm.y)*m[1].rgb*at*at/(dd+1),0);}
float4 ssrps(Q i):SV_Target{float d=D0.SampleLevel(SP,i.uv,0);float3 N=normalize(T0.SampleLevel(SP,i.uv,0).xyz*2-1);float2 dir=N.xy*.02;float2 u=i.uv;float hit=0;[loop]for(int k=0;k<16;k++){u+=dir;float s=T5.SampleLevel(SP,u,min(k/4,4)).x;if(s>d+.002){hit=1;break;}}return float4(T4.SampleLevel(SA,u,0).rgb*hit,hit);}
float4 fogps(Q i):SV_Target{float d=D0.SampleLevel(SP,i.uv,0);float f=1-exp(-.02/(d+.002));return float4(float3(.2,.22,.28)*f,1-f*.6);}
float4 transps(VO i):SV_Target{float4 t=T0.Sample(SA,i.uv+misc.x*.05);float3 bg=T4.SampleLevel(SA,i.p.xy*res.zw+(t.xy-.5)*.02,0).rgb;return float4(t.rgb*.4+bg*.3,.45);}
float4 downps(Q i):SV_Target{float2 h=misc.zw;return (T0.SampleLevel(SA,i.uv+h*float2(-1,-1),0)+T0.SampleLevel(SA,i.uv+h*float2(1,-1),0)+T0.SampleLevel(SA,i.uv+h*float2(-1,1),0)+T0.SampleLevel(SA,i.uv+h*float2(1,1),0))*.25;}
float4 blurps(Q i):SV_Target{float4 c=0;float w=0;[unroll]for(int k=-6;k<=6;k++){float g=exp(-k*k*.08);c+=T0.SampleLevel(SA,i.uv+misc.zw*k*2,0)*g;w+=g;}return c/w+T1.SampleLevel(SA,i.uv,0)*.6;}
float3 yc(float3 c){return float3(dot(c,float3(1,2,1)),dot(c,float3(2,0,-2)),dot(c,float3(-1,2,-1)))*.25;}
float4 taaps(Q i):SV_Target{float2 v=T2.SampleLevel(SP,i.uv,0).xy*0;float3 lo=1e9,hi=-1e9,sum=0;[unroll]for(int y=-1;y<=1;y++)[unroll]for(int x=-1;x<=1;x++){float3 s=yc(T0.SampleLevel(SP,i.uv,0,int2(x,y)).rgb);lo=min(lo,s);hi=max(hi,s);sum+=s*(x==0&&y==0?4:1);}sum/=12;float3 h=yc(T1.SampleLevel(SA,i.uv-v,0).rgb);h=clamp(h,lo,hi);float3 r=lerp(h,sum,.1);return float4(r.x+r.y-r.z,r.x+r.z,r.x-r.y-r.z,1);}
float4 toneps(Q i):SV_Target{float3 c=T0.SampleLevel(SP,i.uv,0).rgb+T1.SampleLevel(SA,i.uv,0).rgb*.15;c*=1.6;c=saturate((c*(2.51*c+.03))/(c*(2.43*c+.59)+.14));float2 q=i.uv-.5;c*=1-dot(q,q)*.6;c=pow(abs(c),1/2.2);return float4(c,dot(c,float3(.3,.59,.11)));}
float4 fxaaps(Q i):SV_Target{float2 t=res.zw;float4 m0=T0.SampleLevel(SA,i.uv,0);float a=T0.SampleLevel(SA,i.uv+t*float2(-1,-1),0).a,b=T0.SampleLevel(SA,i.uv+t*float2(1,-1),0).a,c=T0.SampleLevel(SA,i.uv+t*float2(-1,1),0).a,d=T0.SampleLevel(SA,i.uv+t*float2(1,1),0).a;float2 g=float2(-(a+b-c-d),a+c-b-d);float mn=min(min(a,b),min(c,d)),mx=max(max(a,b),max(c,d));if(mx-mn<.05)return float4(m0.rgb,1);g=clamp(g*8,-8,8)*t;return float4((T0.SampleLevel(SA,i.uv+g*-.166,0).rgb+T0.SampleLevel(SA,i.uv+g*.166,0).rgb)*.5,1);}
float4 uivs(float2 p:ATTRIBUTE0,float2 uv:ATTRIBUTE1,out float2 o:TEXCOORD0):SV_Position{o=uv;return float4(p,0,1);}
float4 uips(float4 p:SV_Position,float2 uv:TEXCOORD0):SV_Target{return float4(T0.Sample(SA,uv).rgb*.5+.4,.7);}
RWBuffer<uint> OG:register(u0);RWStructuredBuffer<LI> OL:register(u1);StructuredBuffer<LI> IL:register(t0);
[numthreads(8,4,1)]void gridcs(uint3 id:SV_DispatchThreadID){uint n=0;uint b=(id.y*32+id.x)*16;float2 c=(float2(id.xy)+.5)/float2(32,16);[loop]for(uint k=0;k<256&&n<14;k++){float2 q=IL[k].pr.xy*.02+.5;if(distance(q,c)<.09){OG[b+1+n]=k;n++;}}OG[b]=n;}
[numthreads(64,1,1)]void lightcs(uint id:SV_DispatchThreadID){LI l=IL[id];l.pr.x+=sin(misc.x+id)*2;l.pr.y+=cos(misc.x*.7+id)*2;OL[id]=l;}
RWTexture2D<float4> OT:register(u0);
[numthreads(8,8,1)]void histcs(uint3 id:SV_DispatchThreadID){float3 c=0;[loop]for(int k=0;k<4;k++)c+=T0.Load(int3(id.xy*2+int2(k&1,k>>1),0)).rgb;OT[id.xy]=float4(log2(dot(c,.25)+1e-4).xxx,1);}
