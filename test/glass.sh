#!/bin/bash
# test/glass.sh: Frame Boost and the upscaler on this Mac's real graphics, in both kinds of program.
set -u
[ "$(uname)" = Darwin ] || { echo "This needs a Mac."; exit 2; }
cd "$(dirname "$0")/.." || exit 1
export MACOSX_DEPLOYMENT_TARGET=14.0; mkdir -p results/glass; rc=0
sw_vers -productVersion; sysctl -n machdep.cpu.brand_string
arches=x86_64; [ "$(uname -m)" != arm64 ] || arches="arm64 x86_64"
for a in $arches; do
  t=$a; [ "$a" != arm64 ] || t=aarch64
  if ! arch -"$a" /usr/bin/true 2>/dev/null; then softwareupdate --install-rosetta --agree-to-license >/dev/null 2>&1; fi
  arch -"$a" /usr/bin/true 2>/dev/null || { echo "$a programs do not run here"; continue; }
  rustup target add $t-apple-darwin >/dev/null 2>&1
  (cd overlay && cargo build --release --locked --lib --target $t-apple-darwin) || { rc=1; continue; }
  clang -arch "$a" -O2 -fobjc-arc -Wall test/glass/wineglass.m -o results/glass/wineglass-$a -framework Cocoa -framework Metal -framework QuartzCore || { rc=1; continue; }
  for how in "${@:-20 12}"; do
    d=$PWD/results/glass/$a-${how// /-}; mkdir -p "$d"; printf '\n### %s, %s\n\n' "$a" "$how" | tee -a results/glass.md
    # shellcheck disable=SC2086 # two numbers
    WINEPRESS_TRACE=1 WINEPRESS_GAME=$d WINEPRESS_MODE=${GLASS_MODE:-dxmt} WINEPRESS_MODES="dxmt d3dmetal" WINEPRESS_VERSUS="dxmt d3dmetal" WINEPRESS_SIZES="faster=1280x800 normal=1440x900" WINEPRESS_SETUP=dxmt.normal.off.plain WINEPRESS_HEADROOM=2 \
      results/glass/wineglass-$a "$PWD/overlay/target/$t-apple-darwin/release/libwinepress_overlay.dylib" "$d" $how 2>&1 | tee -a results/glass.md
    [ "${PIPESTATUS[0]}" -eq 0 ] || rc=1
  done
done
cp ~/Library/Logs/DiagnosticReports/wineglass*.ips results/glass/ 2>/dev/null
exit $rc
