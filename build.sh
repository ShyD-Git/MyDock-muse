#!/bin/bash
# Build MuiClean 0.1.0-log + preference pane (fat arm64 + arm64e that) tren macOS/Xcode.
set -euo pipefail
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
  -install_name "@rpath/MuiClean.dylib" \
  -framework Foundation -framework CoreFoundation \
  MuiClean-source.m -o MuiClean.dylib
xcrun --sdk iphoneos clang \
  -arch arm64 -arch arm64e \
  -isysroot "$SDK" \
  -miphoneos-version-min=16.0 \
  -fobjc-arc -O2 -Wall \
  -bundle \
  -F "$SDK/System/Library/PrivateFrameworks" \
  -framework Foundation -framework CoreFoundation -framework Preferences \
  MuiCleanPrefs.m -o MuiCleanPrefs
echo "=== Verify ==="
ls -la MuiClean.dylib MuiCleanPrefs
shasum -a 256 MuiClean.dylib MuiCleanPrefs
lipo -info MuiClean.dylib
lipo -info MuiCleanPrefs
for f in MuiClean.dylib MuiCleanPrefs; do
  for arch in arm64 arm64e; do
    echo "--- $f $arch ---"
    lipo -extract "$arch" "$f" -output "/tmp/mc-$arch"
    otool -L "/tmp/mc-$arch"
    otool -l "/tmp/mc-$arch" | grep -E "LC_DYLD_CHAINED_FIXUPS|LC_DYLD_INFO|LC_RPATH|LC_CODE_SIGNATURE" || true
  done
done
# Artifact path cua workflow co dinh ten OUT: dong goi ca hai binary vao zip mang ten OUT.
rm -f "$OUT"
zip -q "$OUT" MuiClean.dylib MuiCleanPrefs
ls -la "$OUT"
shasum -a 256 "$OUT"
echo "=== OK ==="
