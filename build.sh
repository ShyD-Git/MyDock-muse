#!/bin/bash
# Build MyDock 2.9.18 RootHide + preference pane (fat arm64 + arm64e that) tren macOS/Xcode.
set -euo pipefail
SRC="MyDock-v2.9.18-roothide-source.m"
OUT="MyDock-v2.9.11-fat-macos.dylib"
echo "=== Xcode / SDK ==="
xcodebuild -version
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
echo "SDK: $SDK"
xcrun --sdk iphoneos clang \
  -arch arm64 -arch arm64e \
  -isysroot "$SDK" \
  -miphoneos-version-min=16.0 \
  -fobjc-arc -O2 -Wall \
  -dynamiclib \
  -install_name "@rpath/MyDock.dylib" \
  -framework Foundation -framework UIKit \
  -framework CoreFoundation -framework CoreGraphics \
  -framework NaturalLanguage \
  "$SRC" -o MyDock.dylib
xcrun --sdk iphoneos clang \
  -arch arm64 -arch arm64e \
  -isysroot "$SDK" \
  -miphoneos-version-min=16.0 \
  -fobjc-arc -O2 -Wall \
  -bundle \
  -F . \
  -framework Foundation -framework CoreFoundation -framework UIKit -framework CoreGraphics -framework Preferences \
  MyDockPrefs.m -o MyDockPrefs
echo "=== Verify ==="
ls -la MyDock.dylib MyDockPrefs
shasum -a 256 MyDock.dylib MyDockPrefs
lipo -info MyDock.dylib
lipo -info MyDockPrefs
for f in MyDock.dylib MyDockPrefs; do
  for arch in arm64 arm64e; do
    echo "--- $f $arch ---"
    lipo -extract "$arch" "$f" -output "/tmp/md-$arch"
    otool -L "/tmp/md-$arch"
    otool -l "/tmp/md-$arch" | grep -E "LC_DYLD_CHAINED_FIXUPS|LC_DYLD_INFO|LC_RPATH|LC_CODE_SIGNATURE" || true
  done
done
# Artifact path cua workflow co dinh ten OUT: dong goi ca hai binary vao zip mang ten OUT.
rm -f "$OUT"
zip -q "$OUT" MyDock.dylib MyDockPrefs
ls -la "$OUT"
shasum -a 256 "$OUT"
echo "=== OK ==="
