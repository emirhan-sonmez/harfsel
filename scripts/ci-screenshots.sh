#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -lt 2 ]; then
  echo "Usage: $0 <app-path> <out-dir>" >&2
  exit 1
fi

APP_PATH="$1"
OUT_DIR="$2"
BUNDLE_ID="com.emirhansonmez.harfsel"

if [ ! -d "$APP_PATH" ]; then
  echo "App bundle not found: $APP_PATH" >&2
  exit 1
fi

mkdir -p "$OUT_DIR"

DEVICES_JSON="$(xcrun simctl list devices available -j)"

read -r IPHONE_UDID IPAD_UDID < <(
  printf '%s' "$DEVICES_JSON" | python3 -c '
import json, re, sys

data = json.load(sys.stdin)
devices_by_runtime = data.get("devices", {})

def runtime_key(rid):
    if "SimRuntime.iOS-" not in rid:
        return None
    nums = [int(x) for x in re.findall(r"\d+", rid)]
    return tuple(nums)

def natural_key(name):
    parts = re.split(r"(\d+)", name)
    return tuple((0, int(p)) if p.isdigit() else (1, p) for p in parts)

ios_runtimes = []
for rid, devs in devices_by_runtime.items():
    rk = runtime_key(rid)
    avail = [d for d in devs if d.get("isAvailable", False)]
    if rk is not None and avail:
        ios_runtimes.append((rk, avail))

ios_runtimes.sort(key=lambda x: x[0], reverse=True)

def pick(kind, preferred):
    for _, devs in ios_runtimes:
        matching = [d for d in devs if kind in d.get("name", "")]
        if not matching:
            continue
        pref = [d for d in matching if preferred in d.get("name", "")]
        pool = pref if pref else matching
        pool.sort(key=lambda d: natural_key(d.get("name", "")), reverse=True)
        return pool[0]["udid"]
    return ""

iphone = pick("iPhone", "Pro Max")
ipad = pick("iPad", "13-inch")
if not iphone or not ipad:
    sys.stderr.write("Could not find available iPhone and iPad simulators.\n")
    sys.exit(1)
print(iphone, ipad)
'
)

SCREENS="${HARFSEL_SCREENS:-home market market-frames market-celebrations lobby countdown match match-finished match-result notifications howto stage1 stage1-hints lock stage2 transition stage3 final final-choice result leaderboard settings about}"

capture_device() {
  local label="$1"
  local udid="$2"
  xcrun simctl boot "$udid" >/dev/null 2>&1 || true
  xcrun simctl bootstatus "$udid" -b
  xcrun simctl status_bar "$udid" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
  xcrun simctl install "$udid" "$APP_PATH"
  for mode in dark light; do
    xcrun simctl ui "$udid" appearance "$mode"
    for screen in $SCREENS; do
      xcrun simctl launch --terminate-running-process "$udid" "$BUNDLE_ID" -demo -screen "$screen" >/dev/null
      sleep 4
      xcrun simctl io "$udid" screenshot --type=png "$OUT_DIR/${label}-${screen}-${mode}.png" >/dev/null
    done
    xcrun simctl launch --terminate-running-process "$udid" "$BUNDLE_ID" -demo -screen stage1 -theme tiles.wood >/dev/null
    sleep 4
    xcrun simctl io "$udid" screenshot --type=png "$OUT_DIR/${label}-stage1-wood-${mode}.png" >/dev/null
  done
  xcrun simctl shutdown "$udid" >/dev/null 2>&1 || true
}

capture_device "iphone" "$IPHONE_UDID"
capture_device "ipad" "$IPAD_UDID"
