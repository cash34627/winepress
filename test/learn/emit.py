# The trained network as shader code: emit.py NET.pkl > look.wgsl, or emit.py NET.pkl soft > soft.wgsl. With "fitted" at the end for what train.py wrote with FIT=1.
import pickle,sys,numpy as np
p=pickle.load(open(sys.argv[1],'rb'))
n=lambda v:('%.6f'%v).rstrip('0').rstrip('.') if abs(v)>=5e-5 else '0'
def n2(v): s=n(v); return '0.0' if s in('0','-0') else s if '.' in s else s+'.0'
v4=lambda v:'vec4f('+', '.join(n2(x) for x in v)+')'
name=sys.argv[2] if len(sys.argv)>2 else 'look'
# The shaders hand brightness over at a sixteenth, which half floats like better. What train.py
# writes without FIT knows nothing of that: between steps it is the biases that shrink, and the last step gives it back.
if 'fitted' not in sys.argv: p=[(w*(16 if i==len(p)-1 else 1),b/(1 if i==len(p)-1 else 16)) for i,(w,b) in enumerate(p)]
if name=='look': print('''// Written by test/learn/emit.py: the small network that looks at the game's picture and
// says what "enlarge" has to add between its pixels. Each step sees 3x3 pixels of the one
// before, so the last knows about 7x7 of the game's. Trained by test/learn/train.py.
struct Two { @location(0) a: vec4f, @location(1) b: vec4f }
fn near_(o: vec2i) -> vec2i { return clamp(o, vec2i(0), vec2i(p.size) - 1); }''')
else: print('// Written by test/learn/emit.py: the same for pictures that are very soft, see look.wgsl.')
for i,(w,b) in enumerate(p):
    last=i==len(p)-1; ci=w.shape[2]; co=w.shape[3]
    print(f"@fragment fn {name}{i+1}(in: Out) -> {'@location(0) vec4f' if last else 'Two'} {{\n    let o = vec2i(in.pos.xy);")
    gs=range(co//4)
    for g in gs: print(f"    var {'ab'[g]} = {v4(b[g*4:g*4+4])};")
    for t in range(9):
        y,x=t//3-1,t%3-1; at='o' if t==4 else f'near_(o + vec2i({x}, {y}))'
        if i==0:
            print(f"    {{ let l = light(textureLoad(cur, {at}, 0).rgb) * 0.0625 - 0.03125;"+''.join(f" {'ab'[g]} += l * {v4(w[t//3,t%3,0,g*4:g*4+4])};" for g in gs)+" }")
        else:
            print(f"    {{ let at = {at}; let c = textureLoad(cur, at, 0); let d = textureLoad(prev, at, 0);")
            for g in gs: print("      "+f"{'ab'[g]} += "+' + '.join(f"mat4x4f({', '.join(v4(w[t//3,t%3,k*4+j,g*4:g*4+4]) for j in range(4))}) * {'cd'[k]}" for k in range(ci//4))+";")
            print("    }")
    print("    return a;\n}" if last else "    return Two(max(a, vec4f(0.0)), max(b, vec4f(0.0)));\n}")
