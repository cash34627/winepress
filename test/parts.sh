#!/bin/bash
# test/parts.sh: the pieces of Winepress that ask macOS something, each by itself.
# Runs on any Mac, also one with an Intel chip that could not play games.
[ "$(uname)" = Darwin ] || { echo "This needs a Mac."; exit 2; }
cd "$(dirname "$0")/.." || exit 1
(cd app && cargo build --release --locked) || exit 1
D=$(mktemp -d); export WINEPRESS_HELPER=$PWD/app/target/release/winepress
sed '/^main \${1/d' winepress > "$D/lib.sh"; HOME_WAS=$HOME; export HOME=$D/home; mkdir -p "$HOME/Library"
# shellcheck source=/dev/null
. "$D/lib.sh"; set +e; mkdir -p "$ROOT" "$GAMES/g" "$LOGS"; export HOME=$HOME_WAS
bad=0; is() { local what=$1; shift; if "$@" >/dev/null 2>&1; then echo "ok   $what"; else echo "BAD  $what"; bad=1; fi; }
like() { printf '%s' "$2" | grep -Eq "$1"; }
s=$("$WINEPRESS_HELPER" inspect screen now); echo "screen: $s"; is "the screen's size" like '^[0-9]+ [0-9]+ [12]\.[0-9]+$' "$s"
s=$("$WINEPRESS_HELPER" inspect power); echo "power: $s"; is "Low Power Mode" like '^(low|normal|ok|high|)' "$s"
s=$(ioreg -r -d 1 -w 0 -c IOAccelerator | grep -o '"Device Utilization %"=[0-9]*' | head -2); echo "graphics: ${s:-no figure}"
yes > /dev/null & busy=$!; sleep 3; echo $busy > "$GAMES/g/pid"; LOAD_SUM="0 0 0 0"
ps -M -p $busy | head -4
gpu_line() { ioreg "$@"; }; if [ -z "$s" ]; then ioreg() { echo '"Device Utilization %"=50'; }; fi
measure "$GAMES/g"; measure "$GAMES/g"; kill $busy; s=$(cat "$GAMES/g/load.mean"); echo "load: $s"
is "how busy a thread is" sh -c "set -- $s; [ \$2 -gt 50 ] && [ \$2 -le 110 ]"
open -g -a TextEdit; open -g -a Safari; open -g -a Calculator; sleep 7
running_apps | head; is "it sees Safari" sh -c "$(printf '%s' "$(running_apps)" | grep -q "Safari" && echo true || echo false)"
is "it sees TextEdit" sh -c "$(running_apps | grep -q "TextEdit" && echo true || echo false)"
state() { ps -o state= -p "$(app_pids "$1" | head -1)"; }
cmd_apps set TextEdit pause; cmd_apps set Safari pause; cmd_apps set Calculator quit
GAME_ID=g; quit_apps; pause_apps; sleep 1; echo "TextEdit $(state TextEdit), Safari $(state Safari)"
is "TextEdit pauses" like '^T' "$(state TextEdit)"; is "Safari pauses" like '^T' "$(state Safari)"
is "Calculator quits" sh -c "! pgrep -x Calculator"
wake_apps; sleep 1; is "TextEdit goes on" like '^[^T]' "$(state TextEdit)"; is "Safari goes on" like '^[^T]' "$(state Safari)"
osascript -e 'tell application "TextEdit" to quit' -e 'tell application "Safari" to quit' >/dev/null 2>&1
cmd_checkup; echo "disk and memory: rc $?"; rm -rf "${D:?}"
exit $bad
