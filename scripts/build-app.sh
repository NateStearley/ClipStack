#!/bin/bash
# Builds dist/ClipStack.app and dist/ClipStack.dmg.
#
# Without SIGN_IDENTITY, an "Apple Development" certificate is used if you have one, so
# macOS keeps the app's permissions across rebuilds. Otherwise the app is unsigned.
#
# For a build other people can open without warnings, set:
#   SIGN_IDENTITY   e.g. "Developer ID Application: Your Name (TEAMID)"
#   NOTARY_PROFILE  a profile saved with `xcrun notarytool store-credentials`
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ -z "${SIGN_IDENTITY:-}" ]]; then
    SIGN_IDENTITY="$(security find-identity -v -p codesigning |
        awk -F'"' '/"Apple Development/ && !found { print $2; found = 1 }')"
    SIGN_IDENTITY="${SIGN_IDENTITY:--}"
fi
NOTARY_PROFILE="${NOTARY_PROFILE:-}"
APP="dist/ClipStack.app"
DMG="dist/ClipStack.dmg"

if [[ -n "$NOTARY_PROFILE" && "$SIGN_IDENTITY" != "Developer ID"* ]]; then
    echo "Notarizing needs SIGN_IDENTITY set to a Developer ID certificate." >&2
    exit 1
fi

echo "Compiling for Apple silicon and Intel…"
# macOS decides whether an app gets Liquid Glass from the SDK version recorded in it.
# SwiftPM records the minimum macOS version there instead, so pass both explicitly.
MIN_MACOS="$(plutil -extract LSMinimumSystemVersion raw Resources/Info.plist)"
SDK_VERSION="$(xcrun --sdk macosx --show-sdk-version)"
if (( ${SDK_VERSION%%.*} < 26 )); then
    echo "Building ClipStack needs the macOS 26 SDK or later (Xcode 26)." >&2
    exit 1
fi
FLAGS=(
    --arch arm64 --arch x86_64
    -Xlinker -platform_version -Xlinker macos
    -Xlinker "$MIN_MACOS" -Xlinker "$SDK_VERSION"
)
swift build -c release "${FLAGS[@]}"
BIN="$(swift build -c release "${FLAGS[@]}" --show-bin-path)"
if ! vtool -show-build "$BIN/ClipStack" | grep -q "sdk $SDK_VERSION"; then
    echo "The app did not record SDK $SDK_VERSION, so it would not get Liquid Glass." >&2
    exit 1
fi

echo "Assembling the app…"
rm -rf "$APP" "$DMG"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/ClipStack" "$APP/Contents/MacOS/ClipStack"
cp Resources/Info.plist "$APP/Contents/Info.plist"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
swift scripts/make-icon.swift "$WORK/AppIcon.iconset"
iconutil -c icns "$WORK/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"

echo "Signing…"
SIGN_OPTIONS=(--force --options runtime --sign "$SIGN_IDENTITY")
if [[ "$SIGN_IDENTITY" == "Developer ID"* ]]; then SIGN_OPTIONS+=(--timestamp); fi
codesign "${SIGN_OPTIONS[@]}" "$APP"
codesign --verify --strict "$APP"

notarize() {
    xcrun notarytool submit "$1" --keychain-profile "$NOTARY_PROFILE" --wait
}

if [[ -n "$NOTARY_PROFILE" ]]; then
    echo "Notarizing the app…"
    ditto -c -k --keepParent "$APP" "$WORK/ClipStack.zip"
    notarize "$WORK/ClipStack.zip"
    xcrun stapler staple "$APP"
fi

echo "Creating the disk image…"
mkdir "$WORK/dmg"
cp -R "$APP" "$WORK/dmg/"
ln -s /Applications "$WORK/dmg/Applications"
hdiutil create -quiet -volname ClipStack -srcfolder "$WORK/dmg" -format UDZO "$DMG"

if [[ "$SIGN_IDENTITY" == "Developer ID"* ]]; then
    codesign --timestamp --sign "$SIGN_IDENTITY" "$DMG"
fi
if [[ -n "$NOTARY_PROFILE" ]]; then
    echo "Notarizing the disk image…"
    notarize "$DMG"
    xcrun stapler staple "$DMG"
    echo "Done: $DMG is signed, notarized, and ready to share."
else
    echo "Done: $DMG"
    echo "Note: this build is not notarized, so macOS will block it on other people's Macs."
fi
