#!/bin/bash
# Build MyDock 2.9.17 RootHide (fat arm64 + arm64e that) tren macOS/Xcode.
# Ban 2.9.16 dong tren Linux co slice arm64e la arm64 va subtype, khong PAC,
# nap vao SpringBoard arm64e lam Safe Mode. Apple ld64 tao arm64e that.
# Source khong link CydiaSubstrate, khong LC_RPATH.
set -euo pipefail

SRC="MyDock-v2.9.17-roothide-source.m"
OUT="MyDock-v2.9.11-fat-macos.dylib"

echo "=== Xcode / SDK ==="
xcodebuild -version
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
echo "SDK: $SDK"

echo "=== Build fat dylib (arm64 + arm64e) ==="
xcrun --sdk iphoneos clang \
  -arch arm64 -arch arm64e \
  -isysroot "$SDK" \
  -miphoneos-version-min=16.0 \
  -fobjc-arc -O2 \
  -dynamiclib \
  -install_name "@rpath/MyDock.dylib" \
  -framework Foundation -framework UIKit \
  -framework CoreFoundation -framework CoreGraphics \
  -framework NaturalLanguage \
  "$SRC" -o "$OUT"

echo "=== Verify ==="
ls -la "$OUT"
shasum -a 256 "$OUT"
lipo -info "$OUT"
for arch in arm64 arm64e; do
  echo "--- $arch load commands ---"
  lipo -extract "$arch" "$OUT" -output "/tmp/mydock-$arch-check.dylib"
  otool -L "/tmp/mydock-$arch-check.dylib"
  otool -l "/tmp/mydock-$arch-check.dylib" | grep -E "LC_DYLD_CHAINED_FIXUPS|LC_DYLD_INFO|LC_RPATH|LC_CODE_SIGNATURE" || true
done
echo "=== OK: $OUT ==="
