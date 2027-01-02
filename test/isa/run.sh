#!/bin/bash
# Translates shaders into the M1's own machine code (Apple's metal-tt), to see what a change in the translator does.
#   bash test/isa/run.sh OUT
out=$1; mkdir -p "$out"; cd "$(dirname "$0")"
xcrun -sdk macosx metal --version >/dev/null 2>&1 || xcodebuild -downloadComponent MetalToolchain
xcrun -sdk macosx metal-tt --help > "$out/help.txt" 2>&1; man metal-tt 2>/dev/null | col -b > "$out/man.txt"; man metal-pipelines-script 2>/dev/null | col -b >> "$out/man.txt"
t=$(mktemp -d)
# What macOS can do about the order in which the graphics chip takes work.
cat > "$t/probe.m" <<'M'
#import <Metal/Metal.h>
#import <objc/runtime.h>
int main() { id<MTLDevice> d = MTLCreateSystemDefaultDevice(); id q = [d newCommandQueue]; id b = [q commandBuffer];
  for (id o in @[q, b, d]) for (Class c = [o class]; c; c = class_getSuperclass(c)) { unsigned n = 0; Method *m = class_copyMethodList(c, &n);
    for (unsigned i = 0; i < n; i++) { NSString *s = NSStringFromSelector(method_getName(m[i])); if ([s rangeOfString:@"riority" options:0].length || [s rangeOfString:@"QOS" options:0].length) printf("%s %s %s\n", class_getName(c), s.UTF8String, method_getTypeEncoding(m[i])); } }
  for (NSString *n in @[@"setGPUPriority:", @"setBackgroundGPUPriority:"]) { SEL s = NSSelectorFromString(n); if ([q respondsToSelector:s]) for (long v = 0; v < 5; v++) { BOOL (*f)(id, SEL, long) = (void *)[q methodForSelector:s]; printf("%s %ld: %d\n", n.UTF8String, v, f(q, s, v)); } } }
M
(clang -fobjc-arc "$t/probe.m" -framework Metal -framework Foundation -o "$t/probe" && "$t/probe") > "$out/priority.txt" 2>&1
# The overlay's shaders.
for side in old new; do
  xcrun -sdk macosx metal -std=metal3.0 -c "flow/$side.metal" -o "$t/$side.air" && xcrun -sdk macosx metallib "$t/$side.air" -o "$t/$side.metallib" || continue
  for n in $(grep -o '^fragment [A-Za-z0-9_]* [a-z_0-9]*' "flow/$side.metal" | awk '{print $3}'); do
    case $n in rest) c=RGBA8Unorm ;; shrink|halve) c=RG8Unorm ;; sense) c=RG16Float ;; draw|enlarge|refine|lift|merge) c=BGRA8Unorm ;; *) c=RGBA16Float ;; esac
    v=whole; [ "$n" = choose ] && v=scene; more=; case $n in look[12]*|soft[12]*) more=",{\"pixel_format\":\"$c\"}" ;; esac
    echo "{\"libraries\":{\"paths\":[{\"label\":\"l\",\"path\":\"$t/$side.metallib\"}]},\"pipelines\":{\"render_pipelines\":[{\"vertex_function\":\"alias:l#$v\",\"fragment_function\":\"alias:l#$n\",\"color_attachments\":[{\"pixel_format\":\"$c\"}$more]}]}}" > "$t/f.mtlp-json"
    xcrun -sdk macosx metal-tt -arch applegpu_g13g "$t/$side.metallib" "$t/f.mtlp-json" -o "$out/$side.flow_$n.gpu" > "$out/$side.flow_$n.log" 2>&1 || echo "$side $n failed"
  done
done
for side in old/ new/; do side=${side%/}; for l in "$side"/*.metallib; do
  n=$(basename "$l" .metallib); f=alias:l#$n
  case $n in
    cs*) p="\"compute_pipelines\":[{\"compute_function\":\"$f\"}]" ;;
    vs*) p="\"render_pipelines\":[{\"vertex_function\":\"$f\",\"depth_attachment_pixel_format\":\"Depth32Float\"}]" ;;
    ps*) p="\"render_pipelines\":[{\"vertex_function\":\"alias:v#vs_base\",\"fragment_function\":\"$f\",\"color_attachments\":[{\"pixel_format\":\"RGBA8Unorm\"},{\"pixel_format\":\"RGBA8Unorm\"},{\"pixel_format\":\"RGBA8Unorm\"},{\"pixel_format\":\"RGBA8Unorm\"}]}]" ;;
  esac
  echo "{\"libraries\":{\"paths\":[{\"label\":\"l\",\"path\":\"$PWD/$l\"},{\"label\":\"v\",\"path\":\"$PWD/$side/vs_base.metallib\"}]},\"pipelines\":{$p}}" > "$t/$n.mtlp-json"
  xcrun -sdk macosx metal-tt -arch applegpu_g13g "$l" "$t/$n.mtlp-json" -o "$out/$side.$n.gpu" > "$out/$side.$n.log" 2>&1 || echo "$side $n failed"
done; done
ls -la "$out"
