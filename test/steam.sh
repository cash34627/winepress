#!/bin/bash
# test/steam.sh WINEPRESS.APP [SECONDS]
# Sets up Steam for Windows on a real Mac and watches it: which programs run, how
# each start ends, and who ended it. For Macs made for testing.
set -u
[ "$(uname)" = Darwin ] || { echo "This needs a Mac."; exit 2; }
HERE=$(cd "$(dirname "$0")" && pwd -P); OUT=$HERE/../results; mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd -P)
ROOT="$HOME/Library/Application Support/Winepress"; APP=$HOME/Applications/Winepress.app
mkdir -p "$HOME/Applications"; [ -d "$APP" ] || ditto "$1" "$APP"
wp() { WINEPRESS_HELPER="$APP/Contents/MacOS/Winepress" /bin/bash "$APP/Contents/Resources/winepress" "$@" </dev/null; }
wp status | grep -q '"ready":true' || wp setup || exit 1
began=$(date '+%Y-%m-%d %H:%M:%S'); end=$((SECONDS + ${2:-240}))
wp steam > "$OUT/steam-says.txt" 2>&1 & job=$!
was=""
while [ $SECONDS -lt $end ] && kill -0 $job 2>/dev/null; do
  now=$(ps -axo pid=,ppid=,comm= | grep -iE 'steam|wineserver' | grep -v 'steam.sh' | awk '{ n = split($0, p, "/"); print $1, $2, p[n] }')
  if [ "$now" != "$was" ]; then printf -- '-- %s\n%s\n' "$(date +%T)" "$now" >> "$OUT/steam-programs.txt"; was=$now; fi
  sleep 0.5
done
alive=no; if kill -0 $job 2>/dev/null; then alive=yes; fi
screencapture -x "$OUT/steam.png"; wp log steam > "$OUT/steam-log.txt" 2>&1
T=$(find "$ROOT/bottles/steam" -maxdepth 4 -iname steam.exe | head -1); T=$(dirname "$T"); ls -la "$T" > "$OUT/steam-files.txt"; cp "$T"/logs/*.txt "$OUT/" 2>/dev/null
log show --start "$began" --style compact --predicate 'eventMessage CONTAINS[c] "SIGTERM" OR eventMessage CONTAINS[c] "signal 15" OR eventMessage CONTAINS[c] "steam" OR eventMessage CONTAINS[c] "wine"' 2>/dev/null | grep -ivE 'debug' | tail -n 400 > "$OUT/steam-system.txt"
echo "::group::What Winepress says"; cat "$OUT/steam-says.txt"; echo "::endgroup::"
echo "::group::Programs"; head -c 9000 "$OUT/steam-programs.txt"; echo "::endgroup::"
echo "::group::The system's log"; grep -iE 'sigterm|signal 15|terminat|kill' "$OUT/steam-system.txt" | tail -n 60; echo "::endgroup::"
echo "Steam still running after the test: $alive"
wp kill; sleep 3; kill $job 2>/dev/null; wait $job 2>/dev/null
[ $alive = yes ] && ! grep -q 'Terminated' "$OUT/steam-says.txt"
