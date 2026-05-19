#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
VERSION="${COPYTRAIL_VERSION:-1.0.0}"
ARCH="win-x64"
BUILD_DIR="$ROOT/build/$ARCH"
APP_DIR="$ROOT/dist/app"
OUTPUT_DIR="$ROOT/dist"

mkdir -p "$BUILD_DIR" "$APP_DIR" "$OUTPUT_DIR"

x86_64-w64-mingw32-windres \
  "$ROOT/resources/app.rc" \
  -I "$ROOT/resources" \
  -O coff \
  -o "$BUILD_DIR/app.res"

x86_64-w64-mingw32-g++ \
  "$ROOT/src/main.cpp" \
  "$BUILD_DIR/app.res" \
  -std=c++17 \
  -O2 \
  -DUNICODE \
  -D_UNICODE \
  -municode \
  -mwindows \
  -static \
  -static-libgcc \
  -static-libstdc++ \
  -lcomctl32 \
  -lgdiplus \
  -lshell32 \
  -lole32 \
  -luuid \
  -lwinhttp \
  -lshlwapi \
  -lcrypt32 \
  -o "$APP_DIR/CopyTrail.exe"

rm -rf "$APP_DIR/Assets"
cp -R "$ROOT/Assets" "$APP_DIR/Assets"

rm -f "$OUTPUT_DIR/CopyTrail-$VERSION-$ARCH-portable.zip"
(
  cd "$APP_DIR"
  zip -qr "$OUTPUT_DIR/CopyTrail-$VERSION-$ARCH-portable.zip" .
)

makensis \
  "-DAPP_VERSION=$VERSION" \
  "-DAPP_ARCH=$ARCH" \
  "-DAPP_DIR=$APP_DIR" \
  "-DOUTPUT_DIR=$OUTPUT_DIR" \
  "$ROOT/installer/CopyTrail.nsi"

echo "Built $APP_DIR/CopyTrail.exe"
echo "Built $OUTPUT_DIR/CopyTrail-$VERSION-$ARCH-portable.zip"
echo "Built $OUTPUT_DIR/CopyTrail-Setup-$VERSION-$ARCH.exe"
