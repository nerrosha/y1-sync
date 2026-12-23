#!/bin/bash
# Build Y1 Sync.app as a double-clickable bundle.
#
# SwiftPM produces a bare executable; macOS needs an .app layout with an
# Info.plist before it will run as a windowed app (and before the window can
# take focus at all).
set -euo pipefail

cd "$(dirname "$0")"

CONFIG=release
APP_NAME="Y1 Sync"
BUNDLE_ID="local.y1sync"
OUT_DIR="${1:-build}"
APP="$OUT_DIR/$APP_NAME.app"

# Optional switches (used by release.sh):
#   UNIVERSAL=1   build for both Apple silicon and Intel
#   SKIP_SOUNDS=1 leave the third-party UI sounds out of the bundle
#   VERSION=1.2   version shown in the app's Info.plist
VERSION="${VERSION:-1.0}"
ARCH_FLAGS=()
PRODUCTS_DIR=".build/$CONFIG"
if [ "${UNIVERSAL:-0}" = "1" ]; then
    ARCH_FLAGS=(--arch arm64 --arch x86_64)
fi

echo "Building ($CONFIG)…"
swift build -c "$CONFIG" ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --product Y1SyncApp
swift build -c "$CONFIG" ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --product y1sync

if [ "${UNIVERSAL:-0}" = "1" ]; then
    PRODUCTS_DIR="$(swift build -c "$CONFIG" "${ARCH_FLAGS[@]}" --show-bin-path)"
fi
BIN="$PRODUCTS_DIR/Y1SyncApp"
CLI="$PRODUCTS_DIR/y1sync"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp "$BIN" "$APP/Contents/MacOS/Y1SyncApp"
cp "$CLI" "$OUT_DIR/y1sync"
cp "Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

# Appearance-aware icon (light, dark, clear, tinted) for macOS 26 and later,
# compiled from the Icon Composer document. Without it the system darkens the
# flat .icns itself in Dark mode and the black cloud vanishes into the dark
# background. AppIcon.icns above stays as the fallback for older macOS.
ICON_NAME_KEY=""
if xcrun --find actool >/dev/null 2>&1 && [ -d "assets/icon/AppIcon.icon" ]; then
    ICON_TMP="$(mktemp -d)"
    if xcrun actool "$PWD/assets/icon/AppIcon.icon" --compile "$ICON_TMP" \
            --app-icon AppIcon --platform macosx --minimum-deployment-target 14.0 \
            --output-partial-info-plist "$ICON_TMP/partial.plist" >/dev/null 2>&1 \
       && [ -f "$ICON_TMP/Assets.car" ]; then
        cp "$ICON_TMP/Assets.car" "$APP/Contents/Resources/Assets.car"
        ICON_NAME_KEY="<key>CFBundleIconName</key>        <string>AppIcon</string>"
    else
        echo "note: actool could not compile the icon; using AppIcon.icns only"
    fi
    rm -rf "$ICON_TMP"
else
    echo "note: actool not found (needs full Xcode); using AppIcon.icns only"
fi
# Fonts and UI sounds are loaded from Contents/Resources at run time (they are
# deliberately not SwiftPM resources — see Theme/ResourceLocator.swift).
for dir in Fonts Sounds; do
    if [ -d "Resources/$dir" ]; then
        cp -R "Resources/$dir" "$APP/Contents/Resources/$dir"
    fi
done
if [ "${SKIP_SOUNDS:-0}" = "1" ]; then
    rm -f "$APP"/Contents/Resources/Sounds/*.mp3 "$APP"/Contents/Resources/Sounds/*.wav \
          "$APP"/Contents/Resources/Sounds/*.aif "$APP"/Contents/Resources/Sounds/*.m4a
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>            <string>$APP_NAME</string>
    <key>CFBundleDisplayName</key>     <string>$APP_NAME</string>
    <key>CFBundleIdentifier</key>      <string>$BUNDLE_ID</string>
    <key>CFBundleVersion</key>         <string>$VERSION</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundlePackageType</key>     <string>APPL</string>
    <key>CFBundleExecutable</key>      <string>Y1SyncApp</string>
    <key>CFBundleIconFile</key>        <string>AppIcon</string>
    $ICON_NAME_KEY
    <key>LSMinimumSystemVersion</key>  <string>14.0</string>
    <!-- Regular app: without this the process has no Dock icon and the
         window cannot become key. -->
    <key>LSUIElement</key>             <false/>
    <key>NSHighResolutionCapable</key> <true/>
</dict>
</plist>
PLIST

# Ad-hoc signature: unsigned bundles are killed on launch on Apple silicon.
# Signed in a temporary folder and copied back: in a synced folder (iCloud
# Desktop & Documents) the system marks a bundle with an asset catalog with
# Finder info, which codesign refuses as "detritus".
SIGN_TMP="$(mktemp -d)"
if ditto "$APP" "$SIGN_TMP/$APP_NAME.app" \
   && xattr -cr "$SIGN_TMP/$APP_NAME.app" \
   && codesign --force --deep --sign - "$SIGN_TMP/$APP_NAME.app" 2>/dev/null; then
    rm -rf "$APP"
    ditto "$SIGN_TMP/$APP_NAME.app" "$APP"
    # The synced folder tags the copied bundle folder with Finder info again,
    # which `codesign --verify --strict` rejects; it is not part of the
    # signature, so drop it from the bundle root.
    xattr -d com.apple.FinderInfo "$APP" 2>/dev/null || true
    codesign --verify --deep --strict "$APP" 2>/dev/null \
        || echo "note: signature check failed; run: codesign --verify --deep --strict '$APP'"
else
    echo "note: ad-hoc codesign failed; the app may need a right-click > Open"
fi
rm -rf "$SIGN_TMP"

echo
echo "Built: $APP"
echo "CLI:   $OUT_DIR/y1sync"
echo
echo "Run it with:  open '$APP'"
