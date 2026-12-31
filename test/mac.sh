#!/bin/bash
# test/mac.sh WINEPRESS.APP
# Takes the finished app through its whole life on a real Mac: opening it, setting
# itself up, a game, pausing and quitting other apps, saves, and the uninstaller.
# It changes the account it runs in, so use it on a Mac made for testing.
# Everything it finds lands in results/, and the end says what failed.
set -u
[ "$(uname)" = Darwin ] || { echo "This needs a Mac."; exit 2; }
[ -d "${1:-}" ] || { echo "usage: test/mac.sh Winepress.app"; exit 2; }
HERE=$(cd "$(dirname "$0")" && pwd -P); OUT=$HERE/../results; mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd -P)
ROOT="$HOME/Library/Application Support/Winepress"
[ ! -e "$ROOT" ] || { echo "Winepress is already used in this account. Not touching it."; exit 2; }
mkdir -p "$HOME/Applications"; APP=$HOME/Applications/Winepress.app
[ ! -e "$APP" ] || { echo "$APP exists already."; exit 2; }
ditto "$1" "$APP"; HELPER=$APP/Contents/MacOS/Winepress
wp() { WINEPRESS_HELPER="$HELPER" /bin/bash "$APP/Contents/Resources/winepress" "$@" </dev/null; }
good=0; bad=0; : > "$OUT/summary.md"
line() { echo "$1  $2"; echo "- $1 $2" >> "$OUT/summary.md"; }
is() { # is WHAT COMMAND...: passes if the command does
  local what=$1; shift
  if "$@" >> "$OUT/details.log" 2>&1; then good=$((good + 1)); line "✅" "$what"; else bad=$((bad + 1)); line "❌" "$what"; fi
}
note() { line "ℹ️" "$1"; }
shot() { screencapture -x "$OUT/$1.png" 2>/dev/null || true; }
wait_for() { # wait_for SECONDS COMMAND...
  local end=$((SECONDS + $1)); shift
  while [ $SECONDS -lt $end ]; do if "$@" >/dev/null 2>&1; then return 0; fi; sleep 1; done; return 1
}
has() { grep -q "$1" "$2"; }
running() { pgrep -x "$1"; }
gone() { ! pgrep -x "$1"; }
state() { ps -xo state=,comm= | awk -v n="/$1.app/" 'index($0, n) { print substr($1, 1, 1); exit }'; }
paused() { [ "$(state "$1")" = T ]; }
awake() { [ -n "$(state "$1")" ] && ! paused "$1"; }
ready() { wp status | grep -q '"ready":true'; }
note "$(sw_vers -productVersion), $(sysctl -n machdep.cpu.brand_string), $(($(sysctl -n hw.memsize) / 1073741824)) GB"
system_profiler SPDisplaysDataType > "$OUT/graphics.txt" 2>&1

# ---- the file itself
is "The seal is whole" codesign --verify --strict --deep "$APP"
is "The settings file is valid" plutil -lint "$APP/Contents/Info.plist"
is "The app is an Apple silicon program" lipo "$HELPER" -verify_arch arm64
is "The in-game part is an Intel program" lipo "$APP/Contents/Resources/overlay.dylib" -verify_arch x86_64
is "Its script runs in the Mac's own bash" wp help
wp checkup > "$OUT/checkup.txt" 2>&1; is "It looks at power and memory" "$HELPER" inspect power

# ---- the window, which sets everything up by itself once Rosetta is there
if ! arch -x86_64 /usr/bin/true 2>/dev/null; then softwareupdate --install-rosetta --agree-to-license > "$OUT/rosetta.txt" 2>&1; fi
open "$APP"; is "The app opens" wait_for 20 running Winepress; sleep 8; shot 1-first-start
is "It is still open after ten seconds" running Winepress
t=$SECONDS; is "The app sets itself up" wait_for 700 ready; note "Setup took $((SECONDS - t)) seconds"; shot 2-set-up
if ! ready; then wp setup > "$OUT/setup.txt" 2>&1; is "Setup works from the command" ready; fi
# The first start also compares the graphics engines, which needs no window.
wait_for 150 has '^ENGINE' "$ROOT/speedtest/shown"; sleep 3
[ -s "$ROOT/speedtest/shown" ] || wp speedtest > "$OUT/speedtest.txt" 2>&1
cp "$ROOT"/speedtest/*.log "$ROOT/speedtest/shown" "$OUT/" 2>/dev/null
while read -r word engine fps rest; do if [ "$word" = RESULT ]; then note "Speed test, $engine: $fps FPS $([ "$fps" != 0 ] || echo "($rest)")"; fi; done < "$ROOT/speedtest/shown"
is "At least one graphics engine draws here" grep -qE '^RESULT [a-z0-9]+ [1-9]' "$ROOT/speedtest/shown"
wp health > "$OUT/health.txt" 2>&1; is "Health finds no problem" sh -c "! grep '^bad' '$OUT/health.txt'"
is "The window is still open after setup" running Winepress; shot 3-library
osascript -e 'tell application "Winepress" to quit' >/dev/null 2>&1; is "It quits when asked" wait_for 10 gone Winepress

# ---- a game
GAME="$HOME/Test Game"; mkdir -p "$GAME"; cp "$HERE/game/TestGame.exe" "$GAME/"
is "It adds a game folder" sh -c "WINEPRESS_HELPER='$HELPER' /bin/bash '$APP/Contents/Resources/winepress' open '$GAME' | tee '$OUT/add.txt' | grep -q '^ADDED '"
ID=$(sed -n 's/^ADDED //p' "$OUT/add.txt" | tail -1)
wp set "$ID" args 45 >> "$OUT/details.log" 2>&1
open -g -a TextEdit; open -g -a Calculator; open -g -a Safari; sleep 6
wp apps set TextEdit pause; wp apps set Safari pause; wp apps set Calculator quit
wp apps > "$OUT/apps.txt"; ps -xo pid=,state=,rss=,comm= | grep '\.app/' > "$OUT/processes.txt"
is "It sees Safari among the open apps" sh -c "ps -ww -xo rss=,comm= | grep -E '^ *[0-9]+ (/Applications/|/System/Applications/|/System/(Volumes/Preboot/)?Cryptexes/App/System/Applications/|/Users/[^/]+/Applications/|/Volumes/)' | grep -q '/Safari.app/'"
wp play "$ID" > "$OUT/play.txt" 2>&1 & player=$!
is "It pauses an app during the game" wait_for 40 paused TextEdit
is "It pauses Safari too" paused Safari
is "It quits an app that should close" gone Calculator
is "The game gets a Direct3D 11 device" wait_for 40 has '^device' "$GAME/result.txt"
sleep 6; shot 4-in-the-game
is "The in-game menu loads" wait_for 5 has 'menu' "$ROOT/games/$ID/overlay.log"
open -a TextEdit; is "A paused app wakes up when you switch to it" wait_for 8 awake TextEdit
wait $player; is "The game ends normally" [ $? -eq 0 ]
cp "$GAME/result.txt" "$ROOT/games/$ID/overlay.log" "$OUT/" 2>/dev/null; cp "$ROOT"/logs/*.log "$OUT/" 2>/dev/null
is "The game drew pictures" grep -qE '^frames [1-9][0-9]' "$GAME/result.txt"; note "The game says: $(tail -1 "$GAME/result.txt" 2>/dev/null)"
is "Everything is awake after the game" sh -c "! ps -xo state=,comm= | grep '\.app/' | grep '^T'"
is "The closed app opens again" wait_for 20 running Calculator
osascript -e 'tell application "TextEdit" to quit' -e 'tell application "Calculator" to quit' -e 'tell application "Safari" to quit' >/dev/null 2>&1

# ---- a sudden end in the middle of a game
open -g -a TextEdit; sleep 3; wp play "$ID" > "$OUT/play2.txt" 2>&1 & sleep 1
is "It pauses the app again" wait_for 40 paused TextEdit
pkill -9 -f 'Resources/winepress play'; is "Apps wake up even if Winepress is killed" wait_for 15 awake TextEdit
wp kill >> "$OUT/details.log" 2>&1; sleep 2

# ---- saves
SAVE=$(find "$ROOT/bottles" -name slot1.sav | head -1)
is "The game wrote its save" [ -n "$SAVE" ]
is "Winepress copied it after the game" sh -c "ls '$ROOT/bottles/'*/saves | grep -q '^[0-9]'"
AT=$(wp saves "$ID" | sed -n 's/^SAVE \([0-9]*\) .*/\1/p' | tail -1); before=$(cat "$SAVE" 2>/dev/null); echo broken > "$SAVE"
wp saves "$ID" restore "$AT" >> "$OUT/details.log" 2>&1; is "Going back brings the save back" sh -c "grep -q '^plays' '$SAVE'"; note "Save before: $before, after: $(cat "$SAVE" 2>/dev/null)"

# ---- away with it
wp uninstall --list > "$OUT/uninstall.txt" 2>&1; wp uninstall >> "$OUT/uninstall.txt" 2>&1
is "The uninstaller finishes" has '^Winepress was uninstalled' "$OUT/uninstall.txt"; sleep 12
find "$HOME/Library" "$HOME/Applications" "$(getconf DARWIN_USER_CACHE_DIR)" "$(getconf DARWIN_USER_TEMP_DIR)" -iname '*winepress*' 2>/dev/null > "$OUT/left.txt"
is "Nothing of Winepress is left" [ ! -s "$OUT/left.txt" ]; cat "$OUT/left.txt"
is "The game itself is still there" [ -f "$GAME/TestGame.exe" ]
cp "$HOME/Library/Logs/DiagnosticReports"/*.ips "$OUT/" 2>/dev/null
echo; echo "$good passed, $bad failed" | tee -a "$OUT/summary.md"
[ $bad -eq 0 ]
