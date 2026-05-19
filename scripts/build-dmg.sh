#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${COPYTRAIL_VERSION:-1.0.0}"
APP_PATH="$ROOT/dist/CopyTrail.app"
DMG_PATH="$ROOT/dist/CopyTrail-$VERSION-macOS.dmg"
STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/copytrail-dmg.XXXXXX")"

cleanup() {
  rm -rf "$STAGE_DIR"
}
trap cleanup EXIT

if [[ ! -d "$APP_PATH" ]]; then
  echo "Missing app bundle: $APP_PATH" >&2
  exit 1
fi

cp -R "$APP_PATH" "$STAGE_DIR/CopyTrail.app"
ln -s /Applications "$STAGE_DIR/Applications"

hdiutil create \
  -volname "CopyTrail" \
  -srcfolder "$STAGE_DIR" \
  -ov \
  -format UDZO \
  "$DMG_PATH"

echo "Built $DMG_PATH"
