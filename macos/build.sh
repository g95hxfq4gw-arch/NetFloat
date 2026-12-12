#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="build/NetFloat.app"
bin="$app/Contents/MacOS/NetFloat"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build/NetFloat.iconset ../dist
cp Info.plist "$app/Contents/"
plutil -lint "$app/Contents/Info.plist"
xcrun swift Icon.swift
iconutil -c icns build/NetFloat.iconset -o "$app/Contents/Resources/NetFloat.icns"
for arch in arm64 x86_64; do
  target="$arch-apple-macosx12.0"
  xcrun clang -Wall -O2 -target "$target" -c Counters.c -o "build/$arch.o"
  xcrun swiftc -swift-version 5 -O -target "$target" -import-objc-header Counters.h \
    Meter.swift main.swift "build/$arch.o" -framework AppKit -o "build/$arch"
done
lipo -create build/arm64 build/x86_64 -output "$bin"
lipo "$bin" -verify_arch arm64 x86_64
lipo "$bin" -archs
codesign --force --sign - "$app"
codesign --verify --strict --verbose "$app"
"$bin" --check
"$bin" --ui-check
mkdir -p build/image
ditto "$app" build/image/NetFloat.app
ln -sfn /Applications build/image/Applications
dmg=../dist/NetFloat-macOS-universal.dmg
hdiutil create -ov -volname "NetFloat" -srcfolder build/image -format UDZO "$dmg"
hdiutil verify "$dmg"
