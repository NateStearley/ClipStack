#!/bin/bash
# Builds dist/AppStore/Sill.pkg, the Mac App Store version, ready to upload with
# Apple's Transporter app.
#
# The App Store version runs in the App Sandbox (Resources/Sill-AppStore.entitlements)
# and is compiled with APP_STORE defined, so `#if APP_STORE` marks code for it alone.
#
# You need, from an Apple Developer Program membership:
#   - an "Apple Distribution" certificate (Xcode → Settings → Accounts → Manage
#     Certificates), for signing the app;
#   - a "Mac Installer Distribution" certificate, for signing the package;
#   - a Mac App Store provisioning profile for the bundle identifier in
#     Resources/Info.plist, downloaded from developer.apple.com.
#
# Settings:
#   PROVISIONING_PROFILE  path to the .provisionprofile file (required)
#   SIGN_IDENTITY         the app certificate; found automatically if you have one
#   INSTALLER_IDENTITY    the package certificate; found automatically if you have one
#   BUILD_NUMBER          replaces CFBundleVersion. Every upload needs a higher one.
set -euo pipefail
cd "$(dirname "$0")/.."

# Prints the name of the first certificate whose name starts with one of the prefixes.
find_identity() {
    local policy="$1"
    shift
    local prefix name
    for prefix in "$@"; do
        name="$(security find-identity -v $policy |
            awk -F'"' -v p="$prefix" 'index($2, p) == 1 && !found { print $2; found = 1 }')"
        if [[ -n "$name" ]]; then echo "$name"; return; fi
    done
}

SIGN_IDENTITY="${SIGN_IDENTITY:-$(find_identity "-p codesigning" \
    "Apple Distribution" "3rd Party Mac Developer Application")}"
# Installer certificates aren't listed under the code signing policy.
INSTALLER_IDENTITY="${INSTALLER_IDENTITY:-$(find_identity "" \
    "Mac Installer Distribution" "3rd Party Mac Developer Installer")}"
PROFILE="${PROVISIONING_PROFILE:-}"
APP="dist/AppStore/Sill.app"
PKG="dist/AppStore/Sill.pkg"

missing=()
[[ -z "$SIGN_IDENTITY" ]] && missing+=("an Apple Distribution certificate (or set SIGN_IDENTITY)")
[[ -z "$INSTALLER_IDENTITY" ]] && missing+=("a Mac Installer Distribution certificate (or set INSTALLER_IDENTITY)")
[[ ! -f "$PROFILE" ]] && missing+=("PROVISIONING_PROFILE set to a Mac App Store provisioning profile")
if (( ${#missing[@]} )); then
    echo "Building for the Mac App Store needs:" >&2
    printf '  - %s\n' "${missing[@]}" >&2
    exit 1
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# The profile names the app and team it is for. The signature must claim the same ones.
security cms -D -i "$PROFILE" > "$WORK/profile.plist"
APP_ID="$(plutil -extract Entitlements.com\\.apple\\.application-identifier raw "$WORK/profile.plist")"
TEAM_ID="$(plutil -extract Entitlements.com\\.apple\\.developer\\.team-identifier raw "$WORK/profile.plist")"
BUNDLE_ID="$(plutil -extract CFBundleIdentifier raw Resources/Info.plist)"
if [[ "$APP_ID" != "$TEAM_ID.$BUNDLE_ID" ]]; then
    echo "The provisioning profile is for $APP_ID, but the app is $TEAM_ID.$BUNDLE_ID." >&2
    exit 1
fi

source scripts/assemble-app.sh
assemble_app "$APP" .build/AppStore -Xswiftc -DAPP_STORE
rm -f "$PKG"

# Its only connections are HTTPS requests for website icons, which need no export
# paperwork. Saying so here skips the question on every upload.
plutil -insert ITSAppUsesNonExemptEncryption -bool NO "$APP/Contents/Info.plist"
if [[ -n "${BUILD_NUMBER:-}" ]]; then
    plutil -replace CFBundleVersion -string "$BUILD_NUMBER" "$APP/Contents/Info.plist"
fi
cp "$PROFILE" "$APP/Contents/embedded.provisionprofile"
# A downloaded profile carries macOS's quarantine mark, which the App Store rejects
# (error 91109). Remove it, and any other extended attribute, from every file.
xattr -cr "$APP"

echo "Signing…"
cp Resources/Sill-AppStore.entitlements "$WORK/app.entitlements"
plutil -insert com\\.apple\\.application-identifier -string "$APP_ID" "$WORK/app.entitlements"
plutil -insert com\\.apple\\.developer\\.team-identifier -string "$TEAM_ID" "$WORK/app.entitlements"
codesign --force --options runtime --timestamp \
    --entitlements "$WORK/app.entitlements" --sign "$SIGN_IDENTITY" "$APP"
codesign --verify --strict "$APP"

echo "Packaging…"
productbuild --component "$APP" /Applications --sign "$INSTALLER_IDENTITY" "$PKG"

VERSION="$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist")"
BUILD="$(plutil -extract CFBundleVersion raw "$APP/Contents/Info.plist")"
echo "Done: $PKG (version $VERSION, build $BUILD)"
echo "Upload it with Apple's Transporter app."
