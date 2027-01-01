#!/bin/bash
# Build MuiClean 0.1.0-log (fat arm64 + arm64e that) tren macOS/Xcode.
# Chi nap vao SpringBoard: an thong bao dan + an breadcrumb quay lai app.
set -euo pipefail
SRC="MuiClean-source.m"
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
  -framework Foundation \
  "$SRC" -o "$OUT"
echo "=== Verify ==="
ls -la "$OUT"
shasum -a 256 "$OUT"
lipo -info "$OUT"
for arch in arm64 arm64e; do
  echo "--- $arch ---"
  lipo -extract "$arch" "$OUT" -output "/tmp/muiclean-$arch.dylib"
  otool -L "/tmp/muiclean-$arch.dylib"
  otool -l "/tmp/muiclean-$arch.dylib" | grep -E "LC_DYLD_CHAINED_FIXUPS|LC_DYLD_INFO|LC_RPATH|LC_CODE_SIGNATURE" || true
done
echo "=== OK ==="
