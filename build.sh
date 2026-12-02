#!/bin/zsh
# Usage:
#   ./build.sh            local build, ad-hoc signed
#   ./build.sh release    Developer ID signed + notarized + stapled, outputs UTCie.zip
#
# Overridable environment variables (release mode):
#   SIGN_IDENTITY   default: "Developer ID Application: Jussi Kuosa (4R27WS7UZC)"
#   NOTARY_PROFILE  default: "UTCie"  (create with: xcrun notarytool store-credentials)
set -euo pipefail
cd "$(dirname "$0")"

MODE="${1:-local}"
SIGN_IDENTITY="${SIGN_IDENTITY:-Developer ID Application: Jussi Kuosa (4R27WS7UZC)}"
NOTARY_PROFILE="${NOTARY_PROFILE:-UTCie}"

APP="UTCie.app"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

rm -rf "$APP" UTCie.zip
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# App icon: Resources/AppIcon.png -> AppIcon.icns
ICONSET="$TMP/AppIcon.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
    sips -z $s $s Resources/AppIcon.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
    sips -z $((s*2)) $((s*2)) Resources/AppIcon.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

# Universal binary (arm64 + x86_64)
swiftc -O -target arm64-apple-macos11  main.swift -o "$TMP/arm64"
swiftc -O -target x86_64-apple-macos11 main.swift -o "$TMP/x86_64"
lipo -create "$TMP/arm64" "$TMP/x86_64" -output "$APP/Contents/MacOS/UTCie"

cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>UTCie</string>
    <key>CFBundleIdentifier</key><string>fi.jussikuosa.utcie</string>
    <key>CFBundleExecutable</key><string>UTCie</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleVersion</key><string>2</string>
    <key>CFBundleShortVersionString</key><string>1.1</string>
    <key>LSMinimumSystemVersion</key><string>11.0</string>
    <key>LSUIElement</key><true/>
</dict>
</plist>
EOF

if [[ "$MODE" == "release" ]]; then
    codesign --force --timestamp --options runtime --sign "$SIGN_IDENTITY" "$APP"
    codesign --verify --strict --verbose=2 "$APP"

    ditto -c -k --keepParent "$APP" "$TMP/UTCie.zip"
    xcrun notarytool submit "$TMP/UTCie.zip" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$APP"
    xcrun stapler validate "$APP"

    # Re-zip after stapling so the distributed archive contains the ticket
    ditto -c -k --keepParent "$APP" UTCie.zip
    spctl --assess --type execute --verbose "$APP"
    echo "Release build ready: UTCie.zip"
else
    codesign --force --sign - "$APP"
    echo "Built $APP (ad-hoc signed, local use only)"
fi

lipo -archs "$APP/Contents/MacOS/UTCie"
