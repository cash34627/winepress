#!/bin/bash
# Builds the Mac half of Winepress's graphics engine (winemetal.so), and the shader helpers it carries.
#   bash test/unix/build.sh SOURCE.tar.xz OUT
set -e
src=$1; out=$2; work=${WORK:-/tmp/wpnative}; llvm=$work/llvm; rm -rf "$work/u"; mkdir -p "$out" "$work/u/o/gen"
if [ ! -d "$llvm/include/llvm" ]; then
  mkdir -p "$llvm"
  curl -sSL "https://github.com/llvm/llvm-project/releases/download/llvmorg-15.0.7/clang%2Bllvm-15.0.7-x86_64-apple-darwin21.0.tar.xz" |
    tar -xJ -C "$llvm" --strip-components 1 --include '*/lib/libLLVM*.a' --include '*/include/llvm/*' --include '*/include/llvm-c/*' --include '*/bin/llvm-config'
fi
tar -xJf "$src" -C "$work/u" --strip-components 1; cd "$work/u"; o=$work/u/o
xcrun -sdk macosx metal --version >/dev/null 2>&1 || xcodebuild -downloadComponent MetalToolchain
for f in msad samplepos tessellation; do
  xcrun -sdk macosx metal -std=metal3.1 --target=air64-apple-macos14.0 -c src/airconv/shaders/air_$f.metal -o "$o/air_$f.air"
  xxd -n air_$f -i "$o/air_$f.air" "$o/gen/air_$f.h"; cp "$o/gen/air_$f.h" "$o/air_$f.air" "$out/"
done
xcrun -sdk macosx metal -std=metal3.1 --target=air64-apple-macos14.0 -c src/dxmt/dxmt_command.metal -o "$o/c.air"; xcrun -sdk macosx metallib "$o/c.air" -o "$out/dxmt_command.metallib"
base="-arch x86_64 -mmacosx-version-min=14.0 -O2 -w -fblocks -DNDEBUG -DDXMT_PAGE_SIZE=4096 -Iinclude/native/windows -Iinclude/native/directx -Iinclude -Ilibs -Isrc/util -Isrc/airconv -Isrc/winemetal -I$o/gen"
export base o llvm
cat > "$o/cc.sh" <<'CC'
f=$1; t=$o/$(echo "$f" | tr / _); k="-std=c++20"
case $f in
  src/airconv/*) k="-std=c++20 -include optional -fno-exceptions -funwind-tables -fno-rtti -D__STDC_CONSTANT_MACROS -D__STDC_FORMAT_MACROS -D__STDC_LIMIT_MACROS -I$llvm/include" ;;
  *.c) k="-x objective-c" ;;
esac
clang $k $base -c "$f" -o "$t.o" 2>"$t.err" || { echo "FAIL $f"; grep error: "$t.err" | head -4; exit 1; }
CC
{ ls libs/DXBCParser/*.cpp src/airconv/*.cpp src/airconv/nt/*.cpp src/airconv/transforms/*.cpp | grep -v airconv_cli; ls src/winemetal/unix/*.c; } | xargs -P "$(sysctl -n hw.ncpu)" -n 1 bash "$o/cc.sh"
# Wine's own two libraries, by name only; the real ones are there when a game runs
echo 'int NtSetEvent(void *a, void *b) { return 0; }' > "$o/nt.c"; clang -arch x86_64 -mmacosx-version-min=14.0 -dynamiclib -install_name @rpath/ntdll.so -o "$o/ntdll.so" "$o/nt.c"
echo 'void *macdrv_functions;' > "$o/mac.c"; clang -arch x86_64 -mmacosx-version-min=14.0 -dynamiclib -install_name @rpath/winemac.so -o "$o/winemac.so" "$o/mac.c"
clang++ -arch x86_64 -mmacosx-version-min=14.0 -dynamiclib -Wl,-dead_strip -Wl,-x -Wl,-install_name,@rpath/winemetal.so -Wl,-rpath,@loader_path/ -Wl,-rpath,@loader_path/../../ -o "$out/winemetal.so" \
  "$o"/src_winemetal_*.o "$o"/src_airconv_*.o "$o"/libs_*.o "$llvm"/lib/libLLVM*.a -Wl,-needed_library,"$o/winemac.so" "$o/ntdll.so" \
  -weak_framework CoreFoundation -weak_framework Metal -framework MetalFX -weak_framework Foundation -weak_framework CoreGraphics -weak_framework QuartzCore -weak_framework ColorSync -weak_framework Cocoa -lsqlite3 -lz -lcurses
strip -x "$out/winemetal.so"; codesign -f -s - "$out/winemetal.so"; otool -L "$out/winemetal.so"; ls -la "$out"
cat > "$o/t.c" <<'T'
#include <dlfcn.h>
#include <stdio.h>
int main(int n, char **a) { void *l = dlopen(a[1], RTLD_NOW); if (!l) { puts(dlerror()); return 1; } int (**f)(void *) = dlsym(l, "__wine_unix_call_funcs"); if (!f) return 2; struct { unsigned long long a, b, c; } v = {0}; f[111](&v); printf("macOS %llu.%llu.%llu\n", v.a, v.b, v.c); int k = 0; while (f[k] || k == 83) k++; printf("%d calls\n", k); return v.a == 0; }
T
cp "$out/winemetal.so" "$o/w.so"; clang -arch x86_64 -o "$o/t" "$o/t.c"; "$o/t" "$o/w.so"
