#!/bin/bash
# Builds Vastra.ipa: the SwiftUI app (iOS 16.0+, arm64). Needs Xcode; there is no project file.
#
#   bash build.sh                        for TrollStore (the iPhone 14 Pro Max on iOS 16.5): ad hoc signed with the
#                                        entitlements in App/app.entitlements (TrollStore keeps them), build/Vastra.ipa
#   VASTRA_FLAVOR=stock bash build.sh    for a stock iPhone (the iPhone 18 Pro Max on iOS 27), to be signed with a
#                                        certificate (RustSign, a developer account, Sideloadly): no private
#                                        entitlements, symbols stripped, build/Vastra-stock.ipa. The signer supplies
#                                        the identity and the profile.
set -euo pipefail
cd "$(dirname "$0")"

FLAVOR="${VASTRA_FLAVOR:-trollstore}"
OUT=build
APP="$OUT/Payload/Vastra.app"
MIN_IOS=16.0
rm -rf "$OUT"
mkdir -p "$APP"

SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
echo "== swift $(xcrun --sdk iphoneos swiftc --version 2>&1 | head -1)"
SOURCES=$(find App -name '*.swift' | sort)
echo "$SOURCES" | sed 's/^/   /'
# shellcheck disable=SC2086
xcrun --sdk iphoneos swiftc \
    -target arm64-apple-ios$MIN_IOS -sdk "$SDK" \
    -swift-version 5 -O -wmo -parse-as-library \
    -module-name Vastra \
    -Xlinker -dead_strip \
    $SOURCES \
    -o "$APP/Vastra" 2>&1 | grep -v "^ld: warning: .*was built for newer iOS version" || true
[ -f "$APP/Vastra" ] || { echo "swiftc failed"; exit 1; }

echo "== asset catalog"
xcrun actool App/Assets.xcassets --compile "$APP" --platform iphoneos \
    --minimum-deployment-target "$MIN_IOS" --target-device iphone \
    --app-icon AppIcon --output-partial-info-plist "$OUT/assets-info.plist" \
    --errors --warnings --output-format human-readable-text

echo "== Info.plist"
cp App/Info.plist "$APP/Info.plist"
/usr/libexec/PlistBuddy -c "Merge $OUT/assets-info.plist" "$APP/Info.plist"
plutil -lint "$APP/Info.plist"
plutil -convert binary1 "$APP/Info.plist"
printf 'APPL????' > "$APP/PkgInfo"

if [ "$FLAVOR" = stock ]; then
    echo "== strip (a phone needs no symbol names)"
    BEFORE=$(stat -f %z "$APP/Vastra")
    xcrun strip -x -S "$APP/Vastra"
    echo "stripped: $BEFORE -> $(stat -f %z "$APP/Vastra") bytes"
    echo "== sign ad hoc, with no entitlements: the certificate signer adds its own"
    codesign --force --sign - --timestamp=none "$APP"
    IPA=Vastra-stock.ipa
else
    echo "== sign (TrollStore keeps these entitlements)"
    codesign --force --sign - --timestamp=none --generate-entitlement-der --entitlements App/app.entitlements "$APP"
    IPA=Vastra.ipa
fi

echo "== package"
(cd "$OUT" && zip -qry "$IPA" Payload)
ls -la "$OUT"
