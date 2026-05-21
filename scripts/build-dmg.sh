#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${COPYTRAIL_VERSION:-1.0.0}"
APP_PATH="$ROOT/dist/CopyTrail.app"
DMG_PATH="$ROOT/dist/CopyTrail-$VERSION-macOS.dmg"
STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/copytrail-dmg.XXXXXX")"
STAGED_APP="$STAGE_DIR/CopyTrail.app"

SIGN_IDENTITY="${COPYTRAIL_SIGNING_IDENTITY:-${DEVELOPER_ID_APPLICATION:-}}"
ENTITLEMENTS="${COPYTRAIL_ENTITLEMENTS:-$ROOT/Resources/CopyTrail.entitlements}"
NOTARIZE="${COPYTRAIL_NOTARIZE:-auto}"
NOTARY_PROFILE="${COPYTRAIL_NOTARY_PROFILE:-}"
APPLE_ID="${COPYTRAIL_APPLE_ID:-}"
APPLE_TEAM_ID="${COPYTRAIL_TEAM_ID:-}"
APPLE_PASSWORD="${COPYTRAIL_APP_SPECIFIC_PASSWORD:-}"

cleanup() {
  rm -rf "$STAGE_DIR"
}
trap cleanup EXIT

require_command() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "Missing required command: $1" >&2
    exit 1
  fi
}

should_notarize() {
  case "$NOTARIZE" in
    1|true|TRUE|yes|YES) return 0 ;;
    0|false|FALSE|no|NO) return 1 ;;
    auto)
      [[ -n "$NOTARY_PROFILE" ]] && return 0
      [[ -n "$APPLE_ID" && -n "$APPLE_TEAM_ID" && -n "$APPLE_PASSWORD" ]]
      return
      ;;
    *)
      echo "Invalid COPYTRAIL_NOTARIZE value: $NOTARIZE" >&2
      echo "Use 1, 0, or auto." >&2
      exit 1
      ;;
  esac
}

sign_app() {
  local codesign_args=(
    --force
    --deep
    --timestamp
    --options runtime
    --sign "$SIGN_IDENTITY"
  )

  if [[ -f "$ENTITLEMENTS" ]]; then
    codesign_args+=(--entitlements "$ENTITLEMENTS")
  fi

  echo "Signing app with: $SIGN_IDENTITY"
  codesign "${codesign_args[@]}" "$STAGED_APP"
  codesign --verify --deep --strict --verbose=2 "$STAGED_APP"
}

sign_dmg() {
  echo "Signing DMG with: $SIGN_IDENTITY"
  codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG_PATH"
  codesign --verify --verbose=2 "$DMG_PATH"
}

submit_notarization() {
  local args=()

  if [[ -n "$NOTARY_PROFILE" ]]; then
    args=(--keychain-profile "$NOTARY_PROFILE")
  elif [[ -n "$APPLE_ID" && -n "$APPLE_TEAM_ID" && -n "$APPLE_PASSWORD" ]]; then
    args=(--apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" --password "$APPLE_PASSWORD")
  else
    echo "Notarization requested, but no credentials were provided." >&2
    echo "Set COPYTRAIL_NOTARY_PROFILE, or set COPYTRAIL_APPLE_ID, COPYTRAIL_TEAM_ID, and COPYTRAIL_APP_SPECIFIC_PASSWORD." >&2
    exit 1
  fi

  echo "Submitting DMG to Apple notarization..."
  xcrun notarytool submit "$DMG_PATH" "${args[@]}" --wait

  echo "Stapling notarization ticket..."
  xcrun stapler staple "$DMG_PATH"
  xcrun stapler validate "$DMG_PATH"

  if [[ "${COPYTRAIL_SKIP_ASSESS:-0}" != "1" ]]; then
    spctl --assess --type open --context context:primary-signature --verbose=4 "$DMG_PATH"
  fi
}

require_command hdiutil
require_command codesign

if [[ "${COPYTRAIL_SKIP_APP_BUILD:-0}" != "1" ]]; then
  "$ROOT/scripts/build-app.sh"
fi

if [[ ! -d "$APP_PATH" ]]; then
  echo "Missing app bundle: $APP_PATH" >&2
  exit 1
fi

cp -R "$APP_PATH" "$STAGED_APP"

if [[ -n "$SIGN_IDENTITY" ]]; then
  sign_app
elif should_notarize; then
  echo "COPYTRAIL_NOTARIZE is enabled, but COPYTRAIL_SIGNING_IDENTITY is missing." >&2
  echo "Use a Developer ID Application identity, for example:" >&2
  echo 'COPYTRAIL_SIGNING_IDENTITY="Developer ID Application: Your Name (TEAMID)"' >&2
  exit 1
else
  echo "No Developer ID signing identity provided; building an ad-hoc local DMG."
fi

ln -s /Applications "$STAGE_DIR/Applications"

hdiutil create \
  -volname "CopyTrail" \
  -srcfolder "$STAGE_DIR" \
  -ov \
  -format UDZO \
  "$DMG_PATH"

if [[ -n "$SIGN_IDENTITY" ]]; then
  sign_dmg
fi

if should_notarize; then
  require_command xcrun
  submit_notarization
elif [[ -n "$SIGN_IDENTITY" ]]; then
  echo "Built a Developer ID signed DMG without notarization."
  echo "Set COPYTRAIL_NOTARIZE=1 and provide notary credentials to remove Gatekeeper warnings."
fi

echo "Built $DMG_PATH"
