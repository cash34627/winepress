#!/bin/bash
# test/bench.sh WINEPRESS.APP
# Measures on a real Mac what each engine and each feature does to the frame rate,
# with test/game/Bench.exe. For Macs made for testing: it uses the account it runs in.
set -u
[ "$(uname)" = Darwin ] || { echo "This needs a Mac."; exit 2; }
HERE=$(cd "$(dirname "$0")" && pwd -P); OUT=$HERE/../results; mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd -P)
suite=${2:-engines}
ROOT="$HOME/Library/Application Support/Winepress"; G="$ROOT/games/bench"
mkdir -p "$HOME/Applications"; [ -d "$HOME/Applications/Winepress.app" ] || ditto "$1" "$HOME/Applications/Winepress.app"
APP=$HOME/Applications/Winepress.app
if [ "$(uname -m)" = x86_64 ] && ! grep -q 'an Intel Mac, for tests' "$APP/Contents/Resources/winepress"; then
  # The engine is an Intel program, so it runs here too, apart from Apple's D3DMetal.
  sed -i '' -e 's/^is_silicon() {.*/is_silicon() { return 0; # an Intel Mac, for tests/' -e 's/^can_d3dmetal() .*/can_d3dmetal() { false; }/' -e 's/^can_d9vk() .*/can_d9vk() { false; }/' "$APP/Contents/Resources/winepress"
fi
wp() { WINEPRESS_HELPER="$APP/Contents/MacOS/Winepress" /bin/bash "$APP/Contents/Resources/winepress" "$@" </dev/null; }
sw_vers -productVersion; sysctl -n machdep.cpu.brand_string hw.ncpu hw.memsize; system_profiler SPDisplaysDataType > "$OUT/graphics.txt"
echo "::group::Setup"; if ! wp setup; then
  echo "::endgroup::"; L=$ROOT/logs/windows-setup.log; cp "$L" "$OUT/"; head -c 9000 "$L"; echo; echo "== end"; tail -n 60 "$L"
  W=$(find "$ROOT" -type f -path '*wswine.bundle/bin/wine*' | head -3); echo "$W"; echo "$W" | while read -r f; do file "$f"; otool -L "$f" | head -20; codesign -dvv "$f" 2>&1 | head -5; done
  ls "$HOME/Library/Logs/DiagnosticReports"; for f in $(ls -t "$HOME/Library/Logs/DiagnosticReports"/*.ips 2>/dev/null | head -2); do head -c 5000 "$f"; echo; done
  exit 1
fi; echo "::endgroup::"
echo "::group::Speed test"; case $suite in features|stress) ;; *) wp speedtest ;; esac; cp "$ROOT"/speedtest/*.log "$OUT/"; tail -n 5 "$ROOT"/speedtest/*.log; echo "::endgroup::"
if [ "$suite" = speed ]; then # only that, and what the engine's own halves say about each other
  grep -H . "$ROOT"/speedtest/{engine,dx12,result} 2>/dev/null; ls -la "$ROOT"/tools/metal/wine/x86_64-unix/
fi
if [ "$suite" = speed ] || [ "$suite" = stress ]; then
  # DirectX 12 from four threads at once, memory used twice, copies and sums beside the picture: every pixel is checked.
  mkdir -p "$HOME/Stress"; cp "$HERE/game/Stress12.exe" "$HOME/Stress/"; wp open "$HOME/Stress"; id=$(ls "$ROOT/games" | grep -i stress | head -1)
  wp set "$id" mode dxmt; wp set "$id" overlay off
  for seed in 7 8; do wp set "$id" args "30 $seed"; wp play "$id" 2>&1 | tail -3; cat "$ROOT/games/$id/engine" 2>/dev/null; echo; grep -aE "GOOD|BAD|FAILED|err:  |warn:  " "$ROOT/logs/$id.log" | sort | uniq -c | sort -rn | head -12; echo "-- log"; cut -c1-300 "$ROOT/logs/$id.log" | grep -av "err:hid\|fixme" | tail -25; ls -t "$HOME/Library/Logs/DiagnosticReports" | head -3; done
  exit 0
fi
mkdir -p "$HOME/Bench"; cp "$HERE/game/Bench.exe" "$HOME/Bench/"
wp open "$HOME/Bench" || exit 1
[ -d "$G" ] || { ls "$ROOT/games"; exit 1; }
printf '| Test | FPS | Slow moments | Shown | Frame ms | Waiting ms | In step %% | Our picture ms | Drawn |\n|---|---|---|---|---|---|---|---|---|\n' > "$OUT/bench-$suite.md"
run() { # run NAME SECONDS OBJECTS WIDTH HEIGHT SYNC [SETTING VALUE]...
  local name=$1 args="$2 $3 $4 $5 $6 $1" line; shift 6
  wp set bench mode dxmt; for k in "boost off" "sharp off" "speed normal" "quick off" "fps off" "overlay on" "limit 0"; do wp set bench ${k% *} ${k#* }; done
  rm -f "$G/engine" "$G/trace"; wp set bench args "$args"
  while [ $# -gt 1 ]; do if [ "$1" = engine ]; then printf standard > "$G/engine"; else wp set bench "$1" "$2"; fi; shift 2; done
  echo "::group::$name"; WINEPRESS_TRACE=1 wp play bench 2>&1 | tail -5; cat "$G/overlay.log" 2>/dev/null; tail -2 "$G/trace" 2>/dev/null
  cp "$G/trace" "$OUT/trace-$name.txt" 2>/dev/null; cp "$ROOT/logs/bench.log" "$OUT/log-$name.txt"; echo "::endgroup::"
  line=$(grep "^$name " "$HOME/Bench/bench.txt" | tail -1); echo "$line"
  # The second half of the trace: by then everything has settled.
  { [ -f "$G/trace" ] && cat "$G/trace"; } | awk -v n="$name" -v line="$line" '{ l[NR] = $0 } END {
    for (i = int(NR / 2) + 1; i <= NR; i++) { split(l[i], f, " "); s += f[4]; fr += f[6]; w += f[8]; st += f[10]; c += f[12]; size = f[16]; k++ } if (!k) k = 1
    split(line, b, " "); if (b[2] == "fps") printf "| %s | %s | %s | %.0f | %.1f | %.1f | %.0f | %.1f | %s |\n", n, b[3], b[5], s/k, fr/k, w/k, st/k, c/k, size; else printf "| %s | %s | | | | | | | |\n", n, line == "" ? "did not run" : line }' >> "$OUT/bench-$suite.md"
}
case $suite in
engines) # which engine is fastest when the processor or the graphics chip is the limit
  for e in "ours dxmt" "standard engine x" "dxvk mode dxvk" "d3dmetal mode d3dmetal"; do
    set -- $e; n=$1; shift; if [ "$n" = ours ]; then set --; fi
    run $n-cpu 10 5000 960 600 0 "$@"; run $n-gpu 10 400 1920 1080 0 "$@"
  done
  run ours-no-menu-cpu 10 5000 960 600 0 overlay off ;;
features) # what Frame Boost, the upscaler and the picture size do
  run plain 12 600 1440 900 0; run plain-sync 12 600 1440 900 1
  run boost 26 600 1440 900 0 boost on
  run boost-heavy 26 600 2560 1440 0 boost on
  run upscaler 16 600 960 600 0 sharp on; run small 16 600 960 600 0
  run smaller-screen 12 600 1440 900 0 speed faster; run quick 12 600 1440 900 0 quick on ;;
esac
cat "$OUT/bench-$suite.md"; cp "$HOME/Bench/bench.txt" "$OUT/bench-$suite.txt"; cp "$HOME/Library/Logs/DiagnosticReports"/*.ips "$OUT/" 2>/dev/null
screencapture -x "$OUT/end-$suite.png"; exit 0
