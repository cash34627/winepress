# Builds the Windows half of Winepress's engine from source.tar.xz, which is DXMT
# with winepress.patch applied (see README.md for the version).
#   python3 build.py SOURCE LLVM_MINGW STANDARD OUT
# LLVM_MINGW is an unpacked llvm-mingw (20260908 was used), STANDARD the folder
# with the standard x86_64 DXMT DLLs, of which winemetal.dll
# is taken over unchanged. The Mac half, winemetal.so, is built by unix.sh on a Mac.
import os,sys,re,subprocess,concurrent.futures as cf
src,T,R,out=[os.path.abspath(a) for a in sys.argv[1:5]]; T+='/bin/'; R+='/'
flags=['-O3','-march=x86-64-v2','-flto=thin','-fprofile-instr-use='+os.path.join(os.path.dirname(os.path.abspath(__file__)),'profile.profdata')]
want=['dxgi','d3d11','d3d10core','d3d12','nvapi64']; obj=out+'/obj'; gen=out+'/gen'
os.makedirs(obj,exist_ok=True); os.makedirs(gen,exist_ok=True)
if not os.path.exists(gen+'/dxmt_command.h'):
    d=open(R+'d3d11.dll','rb').read(); m=d[2809856:2809856+165774]
    open(gen+'/dxmt_command.h','w').write('unsigned char dxmt_command[] = {'+','.join(map(str,m))+'};\nunsigned int dxmt_command_len = %d;\n'%len(m))
    e=subprocess.run([T+'llvm-readobj','--coff-exports',R+'winemetal.dll'],capture_output=True,text=True).stdout
    names=re.findall(r'Name: (\S+)',e); open(gen+'/winemetal.def','w').write('LIBRARY winemetal.dll\nEXPORTS\n'+'\n'.join(n for n in names if n!='winemetal.dll')+'\n')
    subprocess.run([T+'llvm-dlltool','-m','i386:x86-64','-d',gen+'/winemetal.def','-l',gen+'/libwinemetal.a'],check=True)
open(gen+'/version.h','w').write('#pragma once\n\n#define DXMT_VERSION "v0.81-winepress7"\n')
def meson(p,name):
    s=re.search(name+r"\s*\+?= (?:files\()?\[(.*?)\]",open(f'{src}/src/{p}/meson.build').read(),re.S).group(1)
    return [os.path.normpath(f'{src}/src/{p}/{f}') for f in re.findall(r"^\s*'([^']+)'",s,re.M)]
util=meson('util','util_src')+[f'{src}/src/util/'+f for f in ('wsi_monitor_win32.cpp','wsi_window_win32.cpp','wsi_platform_win32.cpp')]
parser=[f'{src}/libs/DXBCParser/'+f for f in ('DXBCUtils.cpp','BlobContainer.cpp','ShaderBinary.cpp')]
dxmt=meson('dxmt','dxmt_src')
sets={'dxgi':meson('dxgi','dxgi_src'),'d3d11':meson('d3d11','d3d11_src')+meson('d3d11','d3d10_src'),'d3d10core':meson('d3d10','d3d10core_src'),'d3d12':meson('d3d12','d3d12_src'),'nvapi64':[src+'/src/nvapi/nvapi.cpp']}
inc=['-I'+src+'/external/nvapi']+['-I'+src+x for x in ('/include','/libs','/src/util','/src/airconv','/src/winemetal','/src/dxmt','/src/dxgi','/src/d3d11','/src/d3d10','/src/d3d12')]+['-I'+gen]
base='-DNDEBUG -DNOMINMAX -D_WIN32_WINNT=0xa00 -DDXMT_PAGE_SIZE=4096 -fblocks -w'.split()+[f'-fmacro-prefix-map={src}/=']
def o(f): return obj+'/'+os.path.relpath(f,src).replace('/','_').replace('..','up')+'.o'
def cc(f):
    t=o(f); dep=t+'.d'
    if os.path.exists(t) and os.path.exists(dep):
        d=open(dep).read().replace('\\\n',' ').split()[1:]
        if all(os.path.exists(x) and os.path.getmtime(x)<=os.path.getmtime(t) for x in d): return ''
    c=[T+('x86_64-w64-mingw32-clang' if f.endswith('.c') else 'x86_64-w64-mingw32-clang++')]+([] if f.endswith('.c') else ['-std=c++20'])+base+flags+inc+['-MMD','-MF',dep,'-c',f,'-o',t]
    if '/dxmt/' not in f and '/libs/' not in f: c.insert(3,'-I'+os.path.dirname(f))
    r=subprocess.run(c,capture_output=True,text=True); return '' if r.returncode==0 else f+'\n'+r.stderr[:1500]
need=set(util+parser+dxmt); [need.update(sets[k]) for k in want]
with cf.ThreadPoolExecutor(4) as e: bad=[x for x in e.map(cc,sorted(need)) if x]
if bad: print('\n'.join(bad[:4])); print(len(bad),'failed'); sys.exit(1)
for a,l in (('dxmt',dxmt+parser),('util',util)):
    if os.path.exists(f'{out}/lib{a}.a'): os.remove(f'{out}/lib{a}.a')
    subprocess.run([T+'llvm-ar','rcs',f'{out}/lib{a}.a']+[o(f) for f in l],check=True)
def link(n):
    dll=f'{out}/{n}.dll'; libs=[o(f) for f in sets[n]]; extra=[out+'/libdxmt.a',out+'/libutil.a']
    if n!='dxgi': extra+=[out+'/libdxgi.a']
    if n=='d3d10core': extra+=[out+'/libd3d11.a']
    d={'d3d10core':'d3d10','nvapi64':'nvapi'}.get(n,n)
    c=[T+'x86_64-w64-mingw32-clang++','-shared','-static']+flags+['-o',dll,f'-Wl,--out-implib,{out}/lib{n}.a','-Wl,--file-alignment=4096','-Wl,--gc-sections',f'{src}/src/{d}/{n}.def']+libs+extra+[gen+'/libwinemetal.a','-lgdi32','-luser32','-luuid','-lole32','-ladvapi32','-lsetupapi']+['-s']
    r=subprocess.run(c,capture_output=True,text=True)
    if r.returncode: print(n,r.stderr[:2500]); return False
    b=bytearray(open(dll,'rb').read()); b[0x40:0x60]=b'Wine builtin DLL'.ljust(32,b'\0'); open(dll,'wb').write(b); print(n,len(b)); return True
for n in want:
    if not link(n): sys.exit(1)
