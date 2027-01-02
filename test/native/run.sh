#!/bin/bash
# Runs Winepress's own graphics engine on this Mac without Windows or Wine, once as it was
# at commit $OLD and once as it is now, and compares speed and pictures.
#   bash test/native/run.sh OLD
set -e
here=$(cd "$(dirname "$0")" && pwd); root=$(cd "$here/../.." && pwd); old=${1:?a commit}
out=${OUT:-$root/results}; work=${WORK:-/tmp/wpnative}; mkdir -p "$out" "$work/gen"
arch=$(uname -m); llvm=$work/llvm
if [ ! -d "$llvm/include/llvm" ]; then
  mkdir -p "$llvm"
  curl -sSL "https://github.com/llvm/llvm-project/releases/download/llvmorg-15.0.7/clang%2Bllvm-15.0.7-x86_64-apple-darwin21.0.tar.xz" |
    tar -xJ -C "$llvm" --strip-components 1 --include '*/lib/libLLVM*.a' --include '*/include/llvm/*' --include '*/include/llvm-c/*' --include '*/bin/llvm-config'
fi
unpack() { mkdir -p "$work/$1"; tar -xJf "$2" -C "$work/$1" --strip-components 1
  # faults that only show without Windows
  perl -pi -e 's/aligned_alloc\(size, alignment\)/aligned_alloc(alignment, (size + alignment - 1) & ~(alignment - 1))/' "$work/$1/src/util/wsi_platform_darwin.cpp"
  # the virtual Mac's driver wants a target even where nothing is drawn; Apple's own chips do not
  perl -pi -e 's/^(\s*)(\w+)\.rasterization_enabled = false;/$1$2.rasterization_enabled = false; $2.colors[0].pixel_format = WMTPixelFormatRGBA8Unorm;/' "$work/$1/src/dxmt/dxmt_command.cpp" "$work/$1/src/d3d11/d3d11_pipeline.cpp"
  python3 "$here/frames.py" "$work/$1/src/dxmt/dxmt_context.cpp"
  # an Intel Mac wants every binding table to begin at a multiple of 256
  perl -pi -e 's/^(  uint64_t PreAllocateArgumentBuffer\(size_t size, size_t alignment\) \{)/$1 alignment = 256;/' "$work/$1/src/d3d11/d3d11_context_impl.cpp"
  perl -pi -e 's/(argbuf_allocator\.allocate\(.*size, )64\)/${1}256)/' "$work/$1/src/dxmt/dxmt_command_queue.hpp"
  # and it belongs to no family of chips that the engine knows
  perl -pi -e 's/device\.supportsFamily\(WMTGPUFamilyMac2\)/true/' "$work/$1/src/dxmt/dxmt_format.cpp"; }
git -C "$root" cat-file -e "$old" 2>/dev/null || git -C "$root" fetch -q --depth 1 origin "$old"
git -C "$root" show "$old:engine/source.tar.xz" > "$work/old.tar.xz"
unpack old "$work/old.tar.xz"; unpack new "$root/engine/source.tar.xz"
xcrun -sdk macosx metal --version >/dev/null 2>&1 || xcodebuild -downloadComponent MetalToolchain
build() ( # build NAME : libraries and the scene from $work/NAME
  cd "$work/$1"; o=$work/$1/o; mkdir -p "$o/gen"
  for f in msad samplepos tessellation; do
    xcrun -sdk macosx metal -std=metal3.1 --target=air64-apple-macos14.0 -c src/airconv/shaders/air_$f.metal -o "$o/air_$f.air"
    xxd -n air_$f -i "$o/air_$f.air" "$o/gen/air_$f.h"
  done
  xcrun -sdk macosx metal -c src/dxmt/dxmt_command.metal -o "$o/c.air"; xcrun -sdk macosx metallib "$o/c.air" -o "$o/c.metallib"; xxd -n dxmt_command -i "$o/c.metallib" "$o/gen/dxmt_command.h"
  echo '#define DXMT_VERSION "native"' > "$o/gen/version.h"
  base="-O2 -w -fblocks -DDXMT_NATIVE=1 -DNDEBUG -DNOMINMAX -DDXMT_PAGE_SIZE=4096 -include $here/compat.h -Iinclude/native/windows -Iinclude/native/directx -Iinclude -Ilibs -Isrc/util -Isrc/airconv -Isrc/nativemetal -Isrc/winemetal -Isrc/dxmt -Isrc/dxgi -Isrc/d3d11 -Isrc/d3d10 -I$o/gen"
  export base o llvm
  cat > "$o/cc.sh" <<'CC'
f=$1; t=$o/$(echo "$f" | tr / _); k="-std=c++20"
case $f in
  src/airconv/*) k="-std=c++20 -fno-exceptions -fno-rtti -D__STDC_CONSTANT_MACROS -D__STDC_FORMAT_MACROS -D__STDC_LIMIT_MACROS -I$llvm/include" ;;
  */d3d11_detail.cpp) k="-std=c++20 -include src/util/util_win32_compat.h" ;;
  */sha1.c) k="-x c" ;;
  *.c) k="-x objective-c" ;;
esac
clang $k $base -c "$f" -o "$t.o" 2>"$t.err" || { echo "FAIL $f"; grep error: "$t.err" | head -4; exit 1; }
CC
  { ls src/dxmt/*.cpp src/dxgi/*.cpp src/d3d11/*.cpp src/d3d10/*.cpp src/util/*.cpp src/util/*/*.cpp src/util/sha1/sha1.c libs/DXBCParser/*.cpp src/airconv/*.cpp src/airconv/nt/*.cpp src/airconv/transforms/*.cpp | grep -v 'win32\|airconv_cli'
    echo src/winemetal/winemetal_thunks.c; echo src/winemetal/unix/winemetal_unix.c; echo src/winemetal/unix/cache.c; } > "$o/files"
  xargs -P "$(sysctl -n hw.ncpu)" -n 1 bash "$o/cc.sh" < "$o/files"
  fw="-framework Metal -framework MetalFX -framework Foundation -framework CoreGraphics -framework QuartzCore -framework ColorSync -framework Cocoa"
  parser=$(ls "$o"/libs_*.o)
  clang++ -dynamiclib -Wl,-dead_strip -install_name @rpath/libwinemetal.dylib -o "$o/libwinemetal.dylib" "$o"/src_winemetal_*.o "$o"/src_airconv_*.o $parser "$llvm"/lib/libLLVM*.a $fw -lsqlite3 -lz -lcurses
  shared="$(ls "$o"/src_dxmt_*.o "$o"/src_util_*.o)"
  clang++ -dynamiclib -install_name @rpath/libdxgi.dylib -o "$o/libdxgi.dylib" "$o"/src_dxgi_*.o $shared "$o/libwinemetal.dylib"
  clang++ -dynamiclib -install_name @rpath/libd3d11.dylib -o "$o/libd3d11.dylib" "$o"/src_d3d11_*.o $(ls "$o"/src_d3d10_*.o | grep -v d3d10core) $parser $shared "$o/libdxgi.dylib" "$o/libwinemetal.dylib"
  clang++ -std=c++20 -O2 -w -fblocks -DNOMINMAX -DDXMT_NATIVE=1 -Iinclude/native/windows -Iinclude/native/directx -Iinclude -c "$here/scene.cpp" -o "$o/scene.o"
  clang++ -std=c++20 -O2 -w -fno-objc-arc -c "$here/mac.mm" -o "$o/mac.o"
  clang++ -o "$o/scene" "$o/scene.o" "$o/mac.o" "$o/libd3d11.dylib" "$o/libdxgi.dylib" "$o/libwinemetal.dylib" -framework Metal -framework Foundation -Wl,-rpath,"$o"
)
upscaler() {
( cd "$root/overlay" && cargo build --release --locked --lib 2>&1 | tail -4
  python3 - "$(find "$root" "${CARGO_TARGET_DIR:-$root}" -name flow.rs | head -1)" "$work" <<'P'
import ast,re,sys
s=open(sys.argv[1]).read(); m=re.search(r'METAL: &str = ("(?:[^"\\]|\\.)*")',s)
open(sys.argv[2]+"/flow.metal","w").write(ast.literal_eval(m.group(1)))
open(sys.argv[2]+"/names.txt","w").write("\n".join(" ".join(x) for x in re.findall(r'\("(\w+)", "(\w+)"\)',s)))
P
  clang++ -std=c++20 -O2 -w -fobjc-arc "$here/upscale.mm" -o "$work/upscale" -framework Metal -framework MetalFX -framework QuartzCore -framework Foundation
  clang++ -std=c++20 -O2 "$here/picture.cpp" -o "$work/picture"; "$work/picture" 2880 1800 4 0 "$out/large.ppm"
  for size in "1440 900 2" "1440 900 2 10" "1920 1200 2"; do
    set -- $size; n=$1x$2-${4:-0}; "$work/picture" $1 $2 $3 ${4:-0} "$out/small.ppm"; mkdir -p "$out/$n"
    echo "## The upscaler, $1x$2 to 2880x1800, noise ${4:-0}"; echo '```'; "$work/upscale" "$work/flow.metal" "$work/names.txt" "$out/small.ppm" "$out/large.ppm" "$out/$n" 2>&1; echo '```'
    rm -f "$out/$n"/up*.ppm
  done )
}
if [ -n "${PROBE:-}" ]; then # only: what can this Mac draw, and which upscaler is better?
  clang++ -std=c++20 -O1 -w -fobjc-arc "$here/probe.mm" -o "$work/probe" -framework Metal -framework Foundation; "$work/probe" 2>&1 || true
  upscaler
  exit 0
fi
build old; build new
{
echo "## The engine without Windows, on $(sysctl -n machdep.cpu.brand_string)"
for round in 1 2 3; do for v in old new; do for loads in 1 0; do [ $v$loads != old0 ] || continue
  echo "### $v, round $round$([ $loads = 1 ] || echo ", without needless loads")"; echo '```'
  ( cd "$work/$v/o" && DXMT_KEEP_LOADS=$loads DXMT_LOG_LEVEL=error MTL_SHADER_VALIDATION=0 perl -e 'alarm 120; exec @ARGV' ./scene "${FRAMES:-240}" "${DRAWS:-1500}" 1440 900 "$out/$v$loads.ppm" 2>&1 | grep -v 'not implemented' | tail -20 ) || echo "ended with an error"
  echo '```'
done; done; done
for v in old new; do ( cd "$work/$v/o" && echo "$v" && TRAP=1 DXMT_KEEP_LOADS=0 DXMT_LOG_LEVEL=error perl -e 'alarm 60; exec @ARGV' ./scene 2>&1 | grep -v 'not implemented' | tail -3 ) || true; done
n=0; for v in old new old new; do n=$((n+1)); ( cd "$work/$v/o" && echo "$v" && DXMT_KEEP_LOADS=0 NEWS=16 SALT=$((n + RANDOM % 1000 * 8)) DXMT_SHADER_CACHE=0 DXMT_LOG_LEVEL=error perl -e 'alarm 60; exec @ARGV' ./scene 130 600 1440 900 "$out/news-$v.ppm" 2>&1 | grep 'new effects\|fail' ) || true; done
cmp "$out/news-old.ppm" "$out/news-new.ppm" || echo "the pictures differ afterwards"
lines() { # MODE FORCE NAME [FRAMES DRAWS] : 0 neither, 1 the second queue, 2 jobs as vertices, 3 both
  echo "overlap $3"; ( cd "$work/new/o" && env DXMT_TWO_LINES=$1 ${2:+FORCE_TAIL=1} DXMT_LOG_LEVEL=error perl -e 'alarm 120; exec @ARGV' ./scene "${4:-${FRAMES:-240}}" "${5:-${DRAWS:-1500}}" 1440 900 "$out/lines-$3.ppm" 2>&1 | grep -v 'not implemented' | tail -8 ) || echo "ended with an error"
  [ "$3" = off ] || [ -n "${4:-}" ] || { if ! python3 "$here/pictures.py" drawn "$out/lines-off.ppm"; then echo "overlap $3: no crash; this Mac draws nothing, so the pictures prove nothing"
  elif cmp "$out/lines-off.ppm" "$out/lines-$3.ppm"; then echo "overlap $3: the same picture"; else echo "overlap $3: the pictures DIFFER"; fi; }; }
lines 0 "" off; lines 1 "" queue; lines 2 "" vertices; lines 3 "" both; lines 3 1 forced; lines 1 1 forced-queue
export MTL_DEBUG_LAYER=1; lines 3 1 checked-by-Metal 12 300; unset MTL_DEBUG_LAYER
for v in old new; do ( cd "$work/$v/o" && echo "$v, checked by Metal:" && MTL_DEBUG_LAYER=1 DXMT_KEEP_LOADS=0 DXMT_LOG_LEVEL=error perl -e 'alarm 120; exec @ARGV' ./scene 12 300 1440 900 2>&1 | grep -v 'not implemented' | sort | uniq -c | sort -rn | head -12 ) || true; done
} | tee "$out/native.md"
python3 "$here/pictures.py" "$out/old1.ppm" "$out/new1.ppm" "$out/new0.ppm" "$out/shown.png" | tee -a "$out/native.md" || true
sips -s format jpeg -s formatOptions 60 "$out/shown.png" --out "$out/shown.jpg" >/dev/null 2>&1 && echo "PICTURE $(base64 -i "$out/shown.jpg" | tr -d '\n')"
upscaler | tee -a "$out/native.md"
for f in "$out"/new*.ppm "$out/old1.ppm" "$out/large.ppm"; do sips -s format png "$f" --out "${f%.ppm}.png" >/dev/null 2>&1 || true; done
find "${out:?}" -maxdepth 1 -name '*.ppm' -delete
if grep -n "failed assertion\|DIFFER\|ended with an error\|Device error\|^fail " "$out/native.md"; then echo "the engine does NOT pass"; exit 1; fi
