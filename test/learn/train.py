import os,sys,glob,time,pickle,functools
import numpy as np, jax, jax.numpy as jnp, optax
from PIL import Image
S=sys.argv[-1].rstrip('/')+'/' # the folder with the pictures
name,shape,secs=sys.argv[1],[int(v) for v in sys.argv[2].split(',')],float(sys.argv[3]); act=sys.argv[4] if len(sys.argv)>4 else 'relu'
def luma(f): a=np.asarray(Image.open(f).convert('RGB'),np.float32)/255; return a@np.array([.299,.587,.114],np.float32)
def load(pat): return [luma(f) for f in sorted(glob.glob(S+pat))]
train=[x for x in load('up/pics/u0[0-6]*.png')+load('up/pics/u070.png')+load('up/pics/b*[02468].png')+load('pics/true_*.ppm')]
test=load('up/pics/u0[789]*.png')[1:][::3]+load('up/pics/p*.png')[:4]
# FIT=1: the last run, with numbers that fit into an instruction of Apple's chips, eight bits each, and
# with brightness at a sixteenth, as the shaders hand it over. The same arithmetic otherwise.
FIT=int(os.environ.get('FIT','0')); AT=1/16 if FIT else 1.
def fits(w):
    a=jnp.abs(w); e=jnp.exp2(jnp.clip(jnp.floor(jnp.log2(jnp.maximum(a,.25))),-2,4)); q=jnp.where(a<.25,jnp.round(a*64)/64,jnp.round(a/e*16)/16*e)
    return w+jax.lax.stop_gradient(jnp.sign(w)*q-w)
done=lambda p:[(np.asarray(fits(w) if FIT else w),np.asarray(b)) for w,b in p]
def net(p,x):  # x: N,H,W,1 -> N,2H,2W
    h=(x-0.5)*AT
    for i,(w,b) in enumerate(p):
        h=jax.lax.conv_general_dilated(h,fits(w) if FIT else w,(1,1),'VALID' if 0 else 'SAME',dimension_numbers=('NHWC','HWIO','NHWC'))+b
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
import os
BLUR=[float(v) for v in os.environ.get('BLUR','.3,.62').split(',')]; SOFT=float(os.environ.get('SOFT','.7')); POINT=int(os.environ.get('POINT','8'))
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
    L=small(H,'area'); k=n//POINT if POINT else 0; L[:k]=small(H[:k],'point')
    # What smoothing over time leaves: most games look like this.
    for i in range(k,n):
        if rng.random()<SOFT: L[i:i+1]=blur(L[i:i+1],rng.uniform(*BLUR))
    m=n//5; L[-m:]+=rng.normal(0,.006,L[-m:].shape)
    T=np.clip(H+CRISP*(H-blur(H,1.0)),0,1)
    return L[...,None].astype(np.float32),T.astype(np.float32)
CRISP=float(sys.argv[5]) if len(sys.argv)>5 else .0
chan=[1]+shape+[4]
INIT=os.environ.get('INIT'); ENERGY=float(os.environ.get('ENERGY','0')); LR=float(os.environ.get('LR','3e-3'))
key=jax.random.PRNGKey(0); p=[]
mul=1 if act=='relu' else 2
ks=[3]*(len(chan)-1)
for i in range(len(chan)-1):
    key,k=jax.random.split(key); ci=chan[i]*(1 if i==0 else mul)
    w=jax.random.normal(k,(ks[i],ks[i],ci,chan[i+1]))*np.sqrt(2/(9*ci))*(.1 if i==len(chan)-2 else 1); p.append((w,jnp.zeros(chan[i+1])))
if INIT: p=[(jnp.asarray(w),jnp.asarray(b)) for w,b in pickle.load(open(INIT,'rb'))]
if INIT and FIT: p=[(w*(16 if i==len(p)-1 else 1),b/(1 if i==len(p)-1 else 16)) for i,(w,b) in enumerate(p)]
lap=lambda a:4*a[:,1:-1,1:-1]-a[:,:-2,1:-1]-a[:,2:,1:-1]-a[:,1:-1,:-2]-a[:,1:-1,2:]
def box(a,n=7): return jax.lax.reduce_window(a,0.,jax.lax.add,(1,n,n),(1,2,2),'VALID')/(n*n)
def energy(a): d=a-box1(a); return jnp.sqrt(box(d*d)+1e-5)
def box1(a): q=jnp.pad(a,((0,0),(2,2),(2,2)),mode='edge'); return jax.lax.reduce_window(q,0.,jax.lax.add,(1,5,5),(1,1,1),'VALID')/25
def loss(p,x,y):
    o=net(p,x)[:,8:-8,8:-8]; t=y[:,8:-8,8:-8]; e=o-t
    l=jnp.mean(jnp.sqrt(e*e+1e-5))+.15*jnp.mean(jnp.abs(lap(e)))
    # A network that is unsure says nothing, and stone turns to plastic: as much fine detail as there was.
    if ENERGY: l+=ENERGY*jnp.mean(jnp.abs(energy(o)-energy(t)))
    return l
T=0
sched=lambda s:3e-3*jnp.maximum(1-s/total,.01)
total=1000.
def psnr(f,soft=0.):
    r=[]
    for a in test:
        a=a[:a.shape[0]//2*2,:a.shape[1]//2*2]; o=np.clip(np.asarray(f(blur(small(a,'area'),soft)[None,...,None].astype(np.float32))),0,1)[0]; r.append(-10*np.log10(np.mean((o-(np.clip(a+CRISP*(a-blur(a,1.0)),0,1) if CRISP else a))[6:-6,6:-6]**2)))
    return float(np.mean(r))
print('bilinear',psnr(jax.jit(base)),psnr(jax.jit(base),.5),sum(a.size for a,_ in [(w,b) for w,b in p]),'weights',flush=True)
opt=optax.inject_hyperparams(optax.adam)(learning_rate=3e-3); st=opt.init(p)
@jax.jit
def step(p,st,x,y):
    l,g=jax.value_and_grad(loss)(p,x,y); u,st=opt.update(g,st); return optax.apply_updates(p,u),st,l
t0=time.time(); i=0; f=jax.jit(net); said=0
while time.time()-t0<secs:
    st.hyperparams['learning_rate']=jnp.float32(LR*max(1-(time.time()-t0)/secs,.01)); x,y=batch(24); p,st,l=step(p,st,x,y); i+=1
    if time.time()-t0>said: print(i,round(time.time()-t0),float(l),round(psnr(lambda v:f(p,v)),3),[round(psnr(lambda v:f(p,v),q),2) for q in(.35,.5,.7,.9)],flush=True); said+=secs/6; pickle.dump(done(p),open(name+'.pkl','wb'))
print('end',i,psnr(lambda v:f(p,v)),psnr(lambda v:f(p,v),.5)); pickle.dump(done(p),open(name+'.pkl','wb'))
