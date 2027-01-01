#!/bin/bash
# Translates shaders into the M1's own machine code (Apple's metal-tt), to see what a change in the translator does.
#   bash test/isa/run.sh OUT
out=$1; mkdir -p "$out"; cd "$(dirname "$0")"
xcrun -sdk macosx metal --version >/dev/null 2>&1 || xcodebuild -downloadComponent MetalToolchain
xcrun -sdk macosx metal-tt --help > "$out/help.txt" 2>&1; man metal-tt 2>/dev/null | col -b > "$out/man.txt"; man metal-pipelines-script 2>/dev/null | col -b >> "$out/man.txt"
t=$(mktemp -d)
for side in */; do side=${side%/}; for l in "$side"/*.metallib; do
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
