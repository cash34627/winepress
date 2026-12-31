#!/bin/bash
# test/away.sh WINEPRESS.APP: whether the uninstaller really removes the app and Steam
# on this Mac, wherever the app was started from. Needs no engine, so any Mac will do.
# It changes the account it runs in, so use it on a Mac made for testing.
[ "$(uname)" = Darwin ] || { echo "This needs a Mac."; exit 2; }
ROOT="$HOME/Library/Application Support/Winepress"; D=$(mktemp -d); bad=0
[ ! -e "$ROOT" ] || { echo "Winepress is already used in this account. Not touching it."; exit 2; }
is() { local what=$1; shift; if "$@" >/dev/null 2>&1; then echo "ok   $what"; else echo "BAD  $what"; bad=1; fi; }
no() { ! "$@"; }
gone() { [ ! -e "$1" ]; }
cat > "$D/hide.m" <<'C'
#import <Foundation/Foundation.h>
#import <dlfcn.h>
// Lets macOS make the hidden copy that it makes for apps fresh from a download.
int main(int n, char **a) { @autoreleasepool {
  void *lib = dlopen("/System/Library/Frameworks/Security.framework/Security", RTLD_LAZY);
  CFURLRef (*make)(CFURLRef, CFURLRef, CFErrorRef *) = dlsym(lib, "SecTranslocateCreateSecureDirectoryForURL");
  CFErrorRef e = NULL; CFURLRef u = make ? make((__bridge CFURLRef)[NSURL fileURLWithPath:@(a[1])], NULL, &e) : NULL;
  if (!u) { NSLog(@"no copy: %@", e); return 1; }
  puts([(__bridge NSURL *)u path].UTF8String); } return 0; }
C
clang -fobjc-arc -framework Foundation -o "$D/hide" "$D/hide.m" || exit 1
fill() { # a made-up library: Steam without games, and what earlier versions left of it
  local t="$ROOT/bottles/steam/drive_c/Program Files (x86)/Steam"
  mkdir -p "$t/bin" "$t/steamapps/common" "$ROOT/bottles/steam/drive_c/users/me" "$ROOT/games/steam" "$ROOT/engine/ro" "$ROOT/logs" "$HOME/Winepress Games/Steam/steamapps/common" "$HOME/Winepress Games/Steam/userdata"
  : > "$ROOT/bottles/steam/.winepress"; echo x > "$t/steam.exe"; echo x > "$t/bin/steamservice.exe"; printf '%s' "$t/steam.exe" > "$ROOT/games/steam/path"; printf Steam > "$ROOT/games/steam/name"; printf steam > "$ROOT/games/steam/bottle"
  echo x > "$ROOT/engine/ro/f"; chmod 500 "$ROOT/engine/ro"; ln -s / "$ROOT/bottles/steam/z"; echo x > "$HOME/Winepress Games/Read me.txt"
}
away() { # away APP: uninstalls with the app at APP
  WINEPRESS_HELPER="$1/Contents/MacOS/Winepress" /bin/bash "$1/Contents/Resources/winepress" uninstall </dev/null > "$D/said" 2>&1; sed 's/^/     /' "$D/said"
}
empty() { is "$1: nothing of Winepress or Steam is left" gone "$ROOT"; is "$1: no folder to clean up" gone "$HOME/Winepress Games"; is "$1: it says so" grep -q '^Winepress was uninstalled' "$D/said"; }
mkdir -p "$HOME/Applications" "$HOME/Downloads"
mark() { xattr -w com.apple.quarantine "0083;$(printf %x "$(date +%s)");Safari;" "$1"; }

fill; ditto "$1" "/Applications/Winepress.app"; away "/Applications/Winepress.app"; empty "In Applications"; is "In Applications: the app is gone" gone "/Applications/Winepress.app"
fill; ditto "$1" "$HOME/Downloads/Winepress.app"; ditto "$1" "/Applications/Winepress.app"; mark "$HOME/Downloads/Winepress.app"
hidden=$("$D/hide" "$HOME/Downloads/Winepress.app"); echo "macOS runs it from: $hidden"; mount | grep -i translocation
is "macOS made a hidden copy" sh -c "case '$hidden' in */AppTranslocation/*) ;; *) false ;; esac"
is "it finds the real app" [ "$("$hidden/Contents/MacOS/Winepress" inspect original "$hidden")" = "$HOME/Downloads/Winepress.app" ]
away "$hidden"; empty "Never moved from Downloads"; is "Never moved: the app is gone" gone "$HOME/Downloads/Winepress.app"; is "Never moved: the copy in Applications too" gone "/Applications/Winepress.app"
# While its window is open, as when someone clicks the button.
fill; ditto "$1" "/Applications/Winepress.app"; open "/Applications/Winepress.app"; sleep 6; is "The window is open" pgrep -x Winepress
away "/Applications/Winepress.app"; empty "While it runs"; is "While it runs: the app is gone" gone "/Applications/Winepress.app"; is "While it runs: it goes on until its window closes" pgrep -x Winepress
pkill -x Winepress; sleep 1
is "Nothing in the Trash" sh -c "! ls '$HOME/.Trash' 2>/dev/null | grep -i winepress"
exit $bad
