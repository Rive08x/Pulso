#!/usr/bin/env bash
# Builds an IPA (iPhone app with the watch app and complications inside) WITHOUT an Apple
# signing certificate. Each bundle is ad-hoc signed with its entitlements so the free-Apple-ID
# signer (WatchBridge) keeps HealthKit when it re-signs.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
rm -rf build
mkdir -p build

xcodebuild archive \
  -project Pulso.xcodeproj \
  -scheme Pulso \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath build/Pulso.xcarchive \
  CURRENT_PROJECT_VERSION="${GITHUB_RUN_NUMBER:-1}" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  | tee build/archive.log | grep -E "error:|warning: .*Pulso|ARCHIVE (SUCCEEDED|FAILED)" || true

APP="build/Pulso.xcarchive/Products/Applications/Pulso.app"
WATCH="$APP/Watch/PulsoWatch.app"
WIDGET="$WATCH/PlugIns/PulsoWidgets.appex"

if [ ! -d "$APP" ]; then
  echo "::error::Archive failed, no Pulso.app"
  tail -n 80 build/archive.log
  exit 1
fi
echo "Bundle layout:"
find "$APP" -maxdepth 4 \( -name "*.app" -o -name "*.appex" \)
[ -d "$WATCH" ]  || { echo "::error::Watch app is not embedded in Pulso.app/Watch"; exit 1; }
[ -d "$WIDGET" ] || { echo "::error::Complications extension is not embedded in the watch app"; exit 1; }

# Inside-out ad-hoc signing with entitlements.
codesign --force --sign - --entitlements Config/Widgets.entitlements "$WIDGET"
codesign --force --sign - --entitlements Config/Watch.entitlements "$WATCH"
codesign --force --sign - --entitlements Config/iOS.entitlements "$APP"
codesign -d --entitlements - "$WATCH" 2>/dev/null | head -n 20 || true

mkdir -p build/ipa/Payload
cp -R "$APP" build/ipa/Payload/
(cd build/ipa && zip -qry ../Pulso.ipa Payload)
ls -lh build/Pulso.ipa
