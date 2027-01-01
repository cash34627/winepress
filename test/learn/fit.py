import sys,glob,time,pickle,functools
import numpy as np, jax, jax.numpy as jnp, optax
from PIL import Image
S=sys.argv[-1].rstrip('/')+'/' # the folder with the pictures
name,shape,secs=sys.argv[1],[int(v) for v in sys.argv[2].split(',')],float(sys.argv[3]); act=sys.argv[4] if len(sys.argv)>4 else 'relu'
def luma(f): a=np.asarray(Image.open(f).convert('RGB'),np.float32)/255; return a@np.array([.299,.587,.114],np.float32)
def load(pat): return [luma(f) for f in sorted(glob.glob(S+pat))]
train=[x for x in load('up/pics/u0[0-6]*.png')+load('up/pics/u070.png')+load('up/pics/b*[02468].png')+load('pics/true_*.ppm')]
test=load('up/pics/u0[789]*.png')[1:][::3]+load('up/pics/p*.png')[:4]
# The numbers that fit into an instruction of Apple's chips: eight bits each.
def fits(w):
    a=jnp.abs(w); e=jnp.exp2(jnp.clip(jnp.floor(jnp.log2(jnp.maximum(a,.25))),-2,4)); q=jnp.where(a<.25,jnp.round(a*64)/64,jnp.round(a/e*16)/16*e)
    return w+jax.lax.stop_gradient(jnp.sign(w)*q-w)
def net(p,x):  # x: N,H,W,1 -> N,2H,2W
    h=(x-0.5)/16
    for i,(w,b) in enumerate(p):
        w=fits(w); h=jax.lax.conv_general_dilated(h,w,(1,1),'VALID' if 0 else 'SAME',dimension_numbers=('NHWC','HWIO','NHWC'))+b
        if i<len(p)-1: h=jax.nn.relu(h) if act=='relu' else jnp.concatenate([jax.nn.relu(h),jax.nn.relu(-h)],-1)
    n,hh,ww,_=h.shape
    h=h.reshape(n,hh,ww,2,2).transpose(0,1,3,2,4).reshape(n,hh*2,ww*2)
    return base(x)+h
def base(x):  # bilinear, as the graphics chip does it
    q=jnp.pad(x[...,0],((0,0),(1,1),(1,1)),mode='edge'); 
    up=lambda v:jnp.repeat(jnp.repeat(v,2,1),2,2)
    c=q[:,1:-1,1:-1]; out=[]
    for dy in(-1,1):
        row=[]
        for dx in(-1,1):
            s=lambda a,b:q[:,1+a:q.shape[1]-1+a,1+b:q.shape[2]-1+b]
            row.append(.5625*c+.1875*s(dy,0)+.1875*s(0,dx)+.0625*s(dy,dx))
        out.append(jnp.stack(row,-1))
    o=jnp.stack(out,-2); n,hh,ww,_,_=o.shape
    return o.transpose(0,1,3,2,4).reshape(n,hh*2,ww*2)
rng=np.random.default_rng(1)
def blur(a,s):
    if s<=0: return a
    k=np.exp(-np.arange(-3,4)**2/(2*s*s)); k/=k.sum()
    for ax in(-1,-2):
        a=np.moveaxis(a,ax,-1); q=np.pad(a,[(0,0)]*(a.ndim-1)+[(3,3)],'edge'); a=sum(k[i]*q[...,i:q.shape[-1]-6+i] for i in range(7)); a=np.moveaxis(a,-1,ax)
    return a
def small(h,kind):
    if kind=='point': # a game without smoothing takes one spot of each pixel, or two
        return .5*(h[...,0::2,0::2]+h[...,1::2,1::2])
    return .25*(h[...,0::2,0::2]+h[...,1::2,0::2]+h[...,0::2,1::2]+h[...,1::2,1::2])
def batch(n,s=112):
    H=np.empty((n,s,s),np.float32)
    for i in range(n):
        a=train[rng.integers(len(train))]; y=rng.integers(0,(a.shape[0]-s)//2+1)*2; x=rng.integers(0,(a.shape[1]-s)//2+1)*2
        c=a[y:y+s,x:x+s]; 
        if rng.random()<.5: c=c[:,::-1]
        if rng.random()<.5: c=c[::-1]
        if rng.random()<.5: c=c.T
        if rng.random()<.4: c=c**rng.uniform(.7,1.8)
        H[i]=c
    L=small(H,'area'); k=n//8; L[:k]=small(H[:k],'point')
    # What smoothing over time leaves: most games look like this.
    for i in range(k,n):
        if rng.random()<.7: L[i:i+1]=blur(L[i:i+1],rng.uniform(.3,.62))
    m=n//5; L[-m:]+=rng.normal(0,.006,L[-m:].shape)
    T=np.clip(H+CRISP*(H-blur(H,1.0)),0,1)
    return L[...,None].astype(np.float32),T.astype(np.float32)
CRISP=float(sys.argv[5]) if len(sys.argv)>5 else .0
chan=[1]+shape+[4]
key=jax.random.PRNGKey(0); p=[]
mul=1 if act=='relu' else 2
ks=[3]*(len(chan)-1)
for i in range(len(chan)-1):
    key,k=jax.random.split(key); ci=chan[i]*(1 if i==0 else mul)
    w=jax.random.normal(k,(ks[i],ks[i],ci,chan[i+1]))*np.sqrt(2/(9*ci))*(.1 if i==len(chan)-2 else 1); p.append((w,jnp.zeros(chan[i+1])))
p=[(jnp.asarray(w*s),jnp.asarray(b*r)) for (w,b),s,r in zip(pickle.load(open(sys.argv[6],'rb')),(16*.049,.094/.049,1/.094),(.049,.094,1.))]
lap=lambda a:4*a[:,1:-1,1:-1]-a[:,:-2,1:-1]-a[:,2:,1:-1]-a[:,1:-1,:-2]-a[:,1:-1,2:]
def loss(p,x,y):
    e=(net(p,x)-y)[:,8:-8,8:-8]; return jnp.mean(jnp.sqrt(e*e+1e-5))+.15*jnp.mean(jnp.abs(lap(e)))
T=200000
sched=lambda s:1.2e-3*jnp.maximum(1-s/total,.01)
total=1000.
def psnr(f,soft=0.):
    r=[]
    for a in test:
        a=a[:a.shape[0]//2*2,:a.shape[1]//2*2]; o=np.clip(np.asarray(f(blur(small(a,'area'),soft)[None,...,None].astype(np.float32))),0,1)[0]; r.append(-10*np.log10(np.mean((o-a)[6:-6,6:-6]**2)))
    return float(np.mean(r))
print('bilinear',psnr(jax.jit(base)),psnr(jax.jit(base),.5),sum(a.size for a,_ in [(w,b) for w,b in p]),'weights',flush=True)
opt=optax.inject_hyperparams(optax.adam)(learning_rate=1.2e-3); st=opt.init(p)
@jax.jit
def step(p,st,x,y):
    l,g=jax.value_and_grad(loss)(p,x,y); u,st=opt.update(g,st); return optax.apply_updates(p,u),st,l
t0=time.time(); i=0; f=jax.jit(net); said=0
while time.time()-t0<secs:
    st.hyperparams['learning_rate']=jnp.float32(1.2e-3*max(1-(time.time()-t0)/secs,.01)); x,y=batch(24); p,st,l=step(p,st,x,y); i+=1
    if time.time()-t0>said: print(i,round(time.time()-t0),float(l),round(psnr(lambda v:f(p,v)),3),round(psnr(lambda v:f(p,v),.5),3),flush=True); said+=secs/6; pickle.dump([(np.asarray(fits(w)),np.asarray(b)) for w,b in p],open(name+'.pkl','wb'))
print('end',i,psnr(lambda v:f(p,v)),psnr(lambda v:f(p,v),.5)); pickle.dump([(np.asarray(fits(w)),np.asarray(b)) for w,b in p],open(name+'.pkl','wb'))
