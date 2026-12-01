#!/usr/bin/env bash
# Builds the watch app for the simulator, runs it on an Apple Watch SE 40 mm and saves a screenshot.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
OUT=build/screenshots
mkdir -p "$OUT"

RUNTIME=$(xcrun simctl list runtimes watchOS -j | python3 -c '
import json,sys
rs=[r for r in json.load(sys.stdin)["runtimes"] if r.get("isAvailable")]
print(rs[-1]["identifier"] if rs else "")')
if [ -z "$RUNTIME" ]; then
  echo "No watchOS simulator runtime, downloading..."
  xcodebuild -downloadPlatform watchOS
  RUNTIME=$(xcrun simctl list runtimes watchOS -j | python3 -c '
import json,sys
rs=[r for r in json.load(sys.stdin)["runtimes"] if r.get("isAvailable")]
print(rs[-1]["identifier"])')
fi

# Newest "Apple Watch SE ... 40mm" that this runtime supports (SE 3 if available).
DEVTYPE=$(xcrun simctl list runtimes watchOS -j | RUNTIME="$RUNTIME" python3 -c '
import json,os,sys
r=[r for r in json.load(sys.stdin)["runtimes"] if r["identifier"]==os.environ["RUNTIME"]][0]
ts=[t for t in r.get("supportedDeviceTypes",[]) if "SE" in t["name"] and "40mm" in t["name"]]
ts=ts or [t for t in r.get("supportedDeviceTypes",[]) if "40mm" in t["name"] or "41mm" in t["name"]]
print(ts[-1]["identifier"] if ts else "")')
echo "Runtime: $RUNTIME  Device: $DEVTYPE"

UDID=$(xcrun simctl create PulsoSE40 "$DEVTYPE" "$RUNTIME")
xcrun simctl boot "$UDID"

xcodebuild build \
  -project Pulso.xcodeproj \
  -scheme PulsoWatch \
  -configuration Debug \
  -destination "id=$UDID" \
  -derivedDataPath build/sim \
  CODE_SIGNING_ALLOWED=NO \
  | tee build/sim-build.log | grep -E "error:|BUILD (SUCCEEDED|FAILED)" || true

WATCH_APP=$(find build/sim/Build/Products -name "PulsoWatch.app" -path "*watchsimulator*" | head -n 1)
[ -n "$WATCH_APP" ] || { echo "::error::Simulator build failed"; tail -n 60 build/sim-build.log; exit 1; }

xcrun simctl install "$UDID" "$WATCH_APP"
BUNDLE_ID=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$WATCH_APP/Info.plist")
NAMES=(hoy energia recuperacion sueno estres gym comida)
for i in 0 1 2 3 4 5 6; do
  xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true
  xcrun simctl launch "$UDID" "$BUNDLE_ID" -demo -page "$i"
  sleep $([ "$i" = 0 ] && echo 10 || echo 4)
  xcrun simctl io "$UDID" screenshot "$OUT/0$((i+1))-${NAMES[$i]}.png"
done
xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true
xcrun simctl launch "$UDID" "$BUNDLE_ID" -demo -workout
sleep 6
xcrun simctl io "$UDID" screenshot "$OUT/08-serie.png"
echo "Screenshots:"; ls -l "$OUT"
