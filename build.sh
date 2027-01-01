#!/bin/bash
# build.sh: makes out/Winepress.app on a Mac with Rust and Apple's command line tools.
# The engine (engine/build.py, engine/unix.sh) and speedtest.exe are built elsewhere.
set -euo pipefail
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=14.0
T=${APP_TARGET:-aarch64-apple-darwin} # the tests also run on Macs with an Intel chip
rustup target add "$T" x86_64-apple-darwin
(cd app && cargo build --release --locked --target "$T")
# Games run as Intel programs, so what is loaded into them has to be one too.
(cd overlay && cargo build --release --locked --lib --target x86_64-apple-darwin)
A=out/Winepress.app/Contents; R=$A/Resources
rm -rf out; mkdir -p $A/MacOS $R/metal $R/Source/src $R/Source/overlay $R/Source/speedtest $R/Source/engine
cp "app/target/$T/release/winepress" $A/MacOS/Winepress
cp app/Info.plist $A/; cp app/Winepress.icns README.md $R/; install -m755 winepress $R/
install -m755 overlay/target/x86_64-apple-darwin/release/libwinepress_overlay.dylib $R/overlay.dylib
cp speedtest/speedtest.exe $R/; cp engine/x86_64-windows/*.dll engine/x86_64-unix/winemetal.so $R/metal/; cp engine/COPYING.LIB $R/metal/LICENSE.txt
cp overlay/font/LICENSE.txt $R/Roboto-LICENSE.txt; cp overlay/FSR-LICENSE.txt $R/
cp app/Cargo.toml app/Cargo.lock app/ui.html $R/Source/; cp app/src/*.rs $R/Source/src/
cp -R overlay/Cargo.toml overlay/Cargo.lock overlay/build.rs overlay/src overlay/font overlay/FSR-LICENSE.txt $R/Source/overlay/
cp speedtest/*.c speedtest/*.h speedtest/*.hlsl $R/Source/speedtest/
cp engine/README.md engine/LICENSE engine/COPYING.LIB engine/winepress.patch engine/source.tar.xz engine/build.py engine/unix.sh engine/profile.profdata $R/Source/engine/
codesign --force --sign - --identifier local.winepress.overlay $R/overlay.dylib
codesign --force --sign - out/Winepress.app
codesign --verify --strict --deep out/Winepress.app
echo "Built out/Winepress.app"
