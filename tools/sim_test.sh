#!/bin/bash
# Builds Vastra for the iOS Simulator, shows the invented demo data and photographs every screen (and each of the
# eight themes), then runs the app's real request paths against the stand-in services of tests/mock_api.py:
# cataloguing new pieces, an occasion (venue research, venue pictures, weather, styling), a mirror check, the
# follow-ups, and a refused key. Meant for the build machine; nothing real is sent anywhere.
# Results: build-sim/shots/*.png, build-sim/vs-diag.log, build-sim/mock.log, build-sim/crashes/.
#
#   bash tools/sim_test.sh                  the oldest iOS from 16 up on this machine, on a Pro Max (closest to the
#                                           16.5 phone; GitHub's macos-15-intel machines start at iOS 18.5)
#   VASTRA_SIM=newest bash tools/sim_test.sh  the newest iOS on this machine that has a Pro Max, with the iPhone 18
#                                           code compiled in (IOS27, App/Info-ios27.plist), as in the stock build
#   VASTRA_PART=screens|ask|themes|requests   one part only (the build machines run the four side by side):
#                                           the empty app, the mirror and the wardrobe; occasions and Me; the eight
#                                           themes; the request paths
set -uo pipefail
cd "$(dirname "$0")/.."

PART="${VASTRA_PART:-all}"
case "$PART" in all | screens | ask | themes | requests) ;; *) echo "no such part: $PART"; exit 1 ;; esac
part() { [ "$PART" = all ] || [ "$PART" = "$1" ]; }

BID=com.cobradarsh.vastra
OUT=build-sim
APP="$OUT/Vastra.app"
SHOTS="$OUT/shots"
rm -rf "$OUT"
mkdir -p "$APP" "$SHOTS" "$OUT/crashes"

echo "== build for the simulator ($PART)"
set -e
ARCH="$(uname -m)"
SDK="$(xcrun --sdk iphonesimulator --show-sdk-path)"
MIN_IOS=16.0
FLAGS=()
if [ "${VASTRA_SIM:-}" = newest ]; then
    MIN_IOS=27.0
    FLAGS=(-D IOS27)
fi
# shellcheck disable=SC2046
xcrun --sdk iphonesimulator swiftc -target "$ARCH-apple-ios$MIN_IOS-simulator" -sdk "$SDK" \
    -swift-version 5 -Onone -parse-as-library -module-name Vastra ${FLAGS[@]+"${FLAGS[@]}"} \
    $(find App -name '*.swift' | sort) -o "$APP/Vastra"
xcrun actool App/Assets.xcassets --compile "$APP" --platform iphonesimulator \
    --minimum-deployment-target "$MIN_IOS" --target-device iphone \
    --app-icon AppIcon --output-partial-info-plist "$OUT/assets-info.plist" \
    --errors --warnings --output-format human-readable-text
cp App/Info.plist "$APP/Info.plist"
/usr/libexec/PlistBuddy -c "Merge $OUT/assets-info.plist" "$APP/Info.plist"
/usr/libexec/PlistBuddy -c "Delete :UIRequiredDeviceCapabilities" "$APP/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleSupportedPlatforms:0 iPhoneSimulator" "$APP/Info.plist"
if [ "$MIN_IOS" = 27.0 ]; then
    /usr/libexec/PlistBuddy -c "Merge App/Info-ios27.plist" -c "Set :MinimumOSVersion $MIN_IOS" "$APP/Info.plist"
fi
codesign --force --sign - --timestamp=none "$APP"

echo "== simulator device"
if [ "${VASTRA_SIM:-}" = newest ]; then
    # The newest iOS on this machine that has a Pro Max (a runtime holding only a folding iPhone is not taken:
    # its two screens need a display number for every picture).
    DEV=$(xcrun simctl list devices available -j | python3 -c '
import json, re, sys
d = json.load(sys.stdin)["devices"]
def version(runtime):
    return tuple(int(n) for n in re.findall(r"[0-9]+", runtime.rsplit(".", 1)[-1]))
phones = [(version(rt), dev) for rt in d if "iOS" in rt for dev in d[rt] if dev["name"].startswith("iPhone")]
phones.sort(key=lambda p: p[0], reverse=True)
best = None
for ok in (lambda n: "Pro Max" in n, lambda n: "Duo" not in n and "Fold" not in n, lambda n: True):
    for _, dev in phones:
        if ok(dev["name"]):
            best = dev["udid"]
            break
    if best:
        break
print(best or "")')
    [ -n "$DEV" ] || { echo "no iPhone simulator on this machine"; xcrun simctl list devices available; exit 1; }
    xcrun simctl list devices available | grep -B60 "$DEV" | grep "^-- " | tail -1 | tee "$OUT/ios.txt" || true
    xcrun simctl list devices available | grep "$DEV" | tee "$OUT/device.txt" || true
else
xcrun simctl list runtimes
# The oldest iOS runtime from 16 up: the closest to the phone this is for (iOS 16.5).
RUNTIME="$(xcrun simctl list runtimes -j | python3 -c '
import json, sys
found = []
for runtime in json.load(sys.stdin)["runtimes"]:
    if runtime.get("isAvailable") and runtime["identifier"].startswith("com.apple.CoreSimulator.SimRuntime.iOS-"):
        version = [int(part) for part in runtime["version"].split(".")]
        if version >= [16, 0]:
            found.append((version, runtime["identifier"]))
found.sort()
print(found[0][1] if found else "")
')"
[ -n "$RUNTIME" ] || { echo "no iOS simulator runtime on this machine"; exit 1; }
echo "runtime: $RUNTIME" | tee "$OUT/ios.txt"
DEV=""
for TYPE in "iPhone 14 Pro Max" "iPhone 15 Pro Max" "iPhone 16 Pro Max" "iPhone 16"; do
    if DEV="$(xcrun simctl create vastra-check "$TYPE" "$RUNTIME" 2>/dev/null)"; then
        echo "device: $TYPE  $DEV" | tee "$OUT/device.txt"
        break
    fi
    DEV=""
done
[ -n "$DEV" ] || { echo "could not create a simulator device"; exit 1; }
fi
xcrun simctl bootstatus "$DEV" -b
xcrun simctl ui "$DEV" appearance dark
xcrun simctl status_bar "$DEV" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 2>/dev/null || true
xcrun simctl install "$DEV" "$APP"
# The app runs on India time, as on the owner's phones (the build machine is on UTC).
SIMCTL_CHILD_TZ=Asia/Kolkata xcrun simctl launch "$DEV" "$BID" -AppleLocale en_IN -AppleLanguages "(en-IN)"
set +e
sleep 10
shot0() { xcrun simctl io "$DEV" screenshot "$SHOTS/$1.png" >/dev/null 2>&1 || echo "screenshot $1 failed"; }
shot0 00-first-launch

DATA="$(xcrun simctl get_app_container "$DEV" "$BID" data)"
[ -d "$DATA" ] || { echo "the app has no data container"; exit 1; }
mkdir -p "$DATA/Library/Caches"
touch "$DATA/Library/Caches/vs-diag"       # turns the test hooks on; the app looks for it when it starts
LOG="$DATA/Library/Caches/vs-diag.log"
CMD="$DATA/Library/Caches/vs-diag-cmd"
# A slow machine can photograph the screen before it has changed: a picture equal to the one before is taken again.
LAST=""
shot() {
    local f="$SHOTS/$1.png"
    sleep "${2:-1.5}"
    for _ in 1 2 3 4; do
        xcrun simctl io "$DEV" screenshot "$f" >/dev/null 2>&1 || echo "screenshot $1 failed"
        { [ -n "$LAST" ] && cmp -s "$LAST" "$f"; } || break
        sleep 1.5
    done
    LAST="$f"
}
xcrun simctl terminate "$DEV" "$BID"
sleep 2
SIMCTL_CHILD_TZ=Asia/Kolkata xcrun simctl launch "$DEV" "$BID" -AppleLocale en_IN -AppleLanguages "(en-IN)"
sleep 8

enc() { python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=""))' "$1"; }
# `simctl openurl` makes the simulator ask "Open in Vastra?", so hooks go in through the command file. The app
# takes the file when it reads it, and every hook writes a line to the log when it is done.
loglines() { if [ -f "$LOG" ]; then wc -l < "$LOG" | tr -d ' '; else echo 0; fi; }
diag() {
    local before i
    before="$(loglines)"
    printf '%s\n' "$1" > "$CMD.new"
    mv "$CMD.new" "$CMD"
    for i in $(seq 1 150); do [ -e "$CMD" ] || break; sleep 0.2; done
    for i in $(seq 1 150); do [ "$(loglines)" -gt "$before" ] && break; sleep 0.2; done
    sleep "${2:-0.8}"
}
waitlog() { local i; for i in $(seq 1 "${2:-120}"); do grep -q "$1" "$LOG" 2>/dev/null && return 0; sleep 0.5; done; echo "never logged: $1"; return 1; }

if part screens; then
echo "== an empty app (no key, no pieces)"
diag machine
diag state
shot 01-mirror-empty
diag "tab?name=wardrobe"; shot 02-wardrobe-empty
diag "sheet?show=1"; shot 03-add-sheet
diag dismiss
diag "tab?name=ask"; shot 04-ask-empty
diag "tab?name=me"; shot 05-me-empty
diag "scroll?to=claude"; shot 06-me-claude-empty
diag model
diag secretcheck
diag keystate
diag "scroll?to=profile"
fi

echo "== demo data (made up, drawn in code, never saved)"
diag "demo?tab=mirror"
diag state

if part screens; then
diag estimate
shot 10-mirror
diag "scroll?to=recent"; shot 11-mirror-recent
# As a tap on its picture opens it (on the newest iOS the picture grows into the screen).
diag "open?kind=check&index=0&zoom=1"; shot 12-check-top 2.5
diag "scroll?to=tweaks"; shot 13-check-tweaks
diag "scroll?to=swaps"; shot 14-check-swaps
diag "scroll?to=colours"; shot 15-check-colours
diag "scroll?to=read"; shot 16-check-read
diag "scroll?to=followup"; shot 17-check-followup
diag back
diag "open?kind=check&index=1"; shot 18-check-second 2
diag back
diag "progress?kind=check&index=0"
diag "open?kind=check&index=0"; shot 19-check-working 2
diag "progress?kind=check&index=0&on=0"
diag back
diag "pending?index=0&look=0"
diag "tab?name=mirror"; diag "scroll?to=top"; shot 20-mirror-pending
diag "pending?on=0"

diag "tab?name=wardrobe"; diag "scroll?to=top"
diag "category?name=upper"; shot 21-wardrobe-upper
diag "category?name=lower"; shot 22-wardrobe-lower
diag "category?name=footwear"; shot 23-wardrobe-footwear
diag "category?name=accessory"; shot 24-wardrobe-accessories
diag "category?name=upper"
diag "open?kind=item&index=0&zoom=1"; shot 25-item 2.5
diag "scroll?to=wear"; shot 26-item-wear
diag "toast?text=Added%203%20pieces"; shot 27-toast 0.6
diag back
diag "item?index=0"
fi

if part ask; then
diag "tab?name=ask"; diag "scroll?to=top"; shot 30-ask-composer
diag "scroll?to=list"; shot 31-ask-list
diag "open?kind=ask&index=0"; shot 32-ask-top 2.5
diag "scroll?to=venue"; shot 33-ask-venue
diag "scroll?to=read"; shot 34-ask-read
diag "scroll?to=look1"; shot 35-ask-look1
diag "scroll?to=look2"; shot 36-ask-look2
diag "scroll?to=avoid"; shot 37-ask-avoid
diag "scroll?to=followup"; shot 38-ask-followup
diag back
diag "open?kind=ask&index=1"; shot 39-ask-failed 2
diag back
diag "progress?kind=ask&index=0&stage=photos"
diag "open?kind=ask&index=0"; shot 40-ask-working-photos 2
diag "progress?kind=ask&index=0&stage=styling"; shot 41-ask-working-styling
diag "progress?kind=ask&index=0&on=0"
diag back
diag "ask?index=0"
diag "check?index=0"

diag "tab?name=me"; diag "scroll?to=top"; shot 45-me
diag "scroll?to=looks"; shot 46-me-looks
diag "scroll?to=theme"; shot 47-me-theme
diag "scroll?to=claude"; shot 48-me-claude
diag "scroll?to=privacy"; shot 49-me-privacy
fi

if part themes; then
echo "== the eight themes"
for T in dusk slate harbor moss velvet mocha lagoon jade; do
    diag "theme?id=$T"
    diag "tab?name=mirror"; diag "scroll?to=top"; shot "50-$T-mirror"
    diag "open?kind=ask&index=0"; shot "51-$T-ask" 2
    diag "scroll?to=look1"; shot "52-$T-look"
    diag back
done
diag "theme?id=dusk"
fi

if part requests; then
echo "== the request paths, against the stand-in services"
PORT=18766
python3 tests/mock_api.py "$PORT" > "$OUT/mock.log" 2>&1 &
MOCK=$!
for _ in $(seq 1 50); do curl -s -o /dev/null "http://127.0.0.1:$PORT/health" && break; sleep 0.1; done
BASE="$(enc "http://127.0.0.1:$PORT")"
diag "base?url=$BASE"
diag "searchbase?url=$BASE"
diag "weatherbase?url=$BASE"
diag "setkey?value=sk-ant-test-0000-ok"
diag keystate
diag checkkey
waitlog "checkkey: " 30
diag "weather?city=Bengaluru&hours=3"
waitlog "weather Bengaluru: " 30
diag "photos?q=$(enc "The Copper Hop Indiranagar interior")&name=$(enc "The Copper Hop")&limit=4"
waitlog "photos hits=" 60

# New pieces are catalogued by themselves once they are prepared.
diag "tab?name=wardrobe"
diag "addsample?category=upper&n=2"
waitlog "tagging asked=" 90
diag "category?name=upper"; diag "scroll?to=U7"; shot 60-wardrobe-new-pieces 2
diag "item?index=6"

# An occasion, start to finish: research, pictures, weather, then the looks (streamed).
diag "runask?text=$(enc "A date at The Copper Hop, Indiranagar")&activity=Dinner"
shot 61-ask-running 2
waitlog "ask done" 120
diag "scroll?to=venue"; shot 62-ask-from-api-venue
diag "scroll?to=look1"; shot 63-ask-from-api-look
diag "ask?index=0"
diag "followup?kind=ask&index=0&text=$(enc "Something more casual, I might go bowling after")"
waitlog "ask followup" 90
diag "scroll?to=followup"; shot 64-ask-followup-from-api
diag back

# A mirror check of a drawn photo, then a question about it.
diag "runcheck?occasion=$(enc "Dinner with friends")"
shot 65-check-running 2
waitlog "check done" 120
diag "scroll?to=top"; shot 66-check-from-api
diag "scroll?to=tweaks"; shot 67-check-from-api-tweaks
diag "check?index=0"
diag "followup?kind=check&index=0&text=$(enc "Would the camel blazer work over this?")"
waitlog "check followup" 90
diag "scroll?to=followup"; shot 68-check-followup-from-api
diag back

# A request stopped half-way, as from the Lock Screen: it ends at once and can be tried again.
diag "setkey?value=sk-ant-test-0000-slow"
diag "runcheck?occasion=x" 1.2
diag "stop?kind=check&index=0"
waitlog "check failed: Stopped" 20
shot 70-check-stopped 1
diag back

# The time a request gets once the app is left (nothing is sent to Claude).
diag "work?seconds=6"
waitlog "work done" 60

# A key Anthropic refuses: the check fails with a plain message.
diag "setkey?value=sk-ant-test-0000-bad"
diag "runcheck?occasion=x"
waitlog "check failed: Anthropic" 60
shot 69-check-bad-key 1
diag back
diag "setkey?value="
kill $MOCK 2>/dev/null
fi
diag state
diag "snapshot?name=end"

cp "$LOG" "$OUT/vs-diag.log" 2>/dev/null
cp "$HOME"/Library/Logs/DiagnosticReports/Vastra* "$OUT/crashes/" 2>/dev/null
xcrun simctl shutdown "$DEV"
ls -la "$SHOTS" "$OUT/crashes"

echo "== results"
cat "$OUT/vs-diag.log"
FAIL=0
need() { grep -q -E "$1" "$OUT/vs-diag.log" || { echo "FAIL: $2"; FAIL=1; }; }
need "demo on items=15 checks=2 asks=2" "the demo data did not load"
if part screens; then
need "machine cores=[0-9]+ memory=[0-9]+ MB" "the machine hook"
need "state demo=false items=0 " "the empty app"
need "secretcheck .*stored=true readback=true .*cleared=true key=none" "a key could not be stored and read back"
need "model claude-opus-5-6" "the model of a new copy"
need "open check 0" "the check did not open"
need "open item 0" "the piece did not open"
fi
if part ask; then need "open ask 1" "the occasions did not open"; fi
if part themes; then need "theme jade" "the last theme"; fi
if part requests; then
need "checkkey: Anthropic accepted the key" "the key check"
need "weather Bengaluru: Bengaluru 21° .*zone=Asia/Kolkata" "the weather lookup"
need "photos hits=5 named=4 fetched=3" "the venue picture search"
need "prepared 2 in [0-9]+ ms" "preparing new pieces"
need "tagging asked=2 got=2" "cataloguing new pieces"
need "ask research found=true" "venue research"
need "ask photos hits=5 named=4 kept=3" "venue pictures (only those naming the venue)"
need "ask weather city=set got=true" "the weather for an occasion"
need "title chars=[0-9]+ after [0-9]+ s" "no title of what the stylist is doing reached the screen"
need "ask done looks=1 photosUsed=1" "no looks through the request path"
need "ask followup looks=1" "the occasion follow-up"
need "check done score=8.3 tweaks=1 swaps=2" "no mirror report through the request path"
need "check followup chars=[0-9]+" "the mirror follow-up"
need "stop check 0 running=true" "nothing was running to be stopped"
need "check failed: Stopped before it was finished" "a stopped request did not end"
need "work done after [0-9]+ s, app active, stopped=false network=true" "work with time of its own"
need "check failed: Anthropic did not accept the key" "a refused key was not reported"
fi
need "snapshot vs-snap-end.png" "the snapshot hook"
if grep -q "unknown command" "$OUT/vs-diag.log"; then echo "FAIL: a hook was not known"; FAIL=1; fi
[ -z "$(ls "$OUT/crashes" 2>/dev/null)" ] || { echo "FAIL: crash reports"; FAIL=1; }
exit $FAIL
