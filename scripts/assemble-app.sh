# Compiles ClipStack and assembles an unsigned app bundle. Sourced by build-app.sh and
# build-appstore.sh, which sign and package it.
#
# Usage: assemble_app <path to .app> <build folder> [extra swift build flags…]
# Give each variant its own build folder, so switching between them never reuses code
# compiled with the other's flags.
# Pass -Xswiftc -DAPP_STORE to compile code inside `#if APP_STORE`.

assemble_app() {
    local app="$1" scratch="$2"
    shift 2

    echo "Compiling for Apple silicon and Intel…"
    # macOS decides whether an app gets Liquid Glass from the SDK version recorded in it.
    # SwiftPM records the minimum macOS version there instead, so pass both explicitly.
    local min_macos sdk_version
    min_macos="$(plutil -extract LSMinimumSystemVersion raw Resources/Info.plist)"
    sdk_version="$(xcrun --sdk macosx --show-sdk-version)"
    if (( ${sdk_version%%.*} < 26 )); then
        echo "Building ClipStack needs the macOS 26 SDK or later (Xcode 26)." >&2
        exit 1
    fi
    local flags=(
        --arch arm64 --arch x86_64
        -Xlinker -platform_version -Xlinker macos
        -Xlinker "$min_macos" -Xlinker "$sdk_version"
        "$@"
    )
    swift build -c release --scratch-path "$scratch" "${flags[@]}"
    local bin
    bin="$(swift build -c release --scratch-path "$scratch" "${flags[@]}" --show-bin-path)"
    if ! vtool -show-build "$bin/ClipStack" | grep -q "sdk $sdk_version"; then
        echo "The app did not record SDK $sdk_version, so it would not get Liquid Glass." >&2
        exit 1
    fi

    echo "Assembling the app…"
    rm -rf "$app"
    mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
    cp "$bin/ClipStack" "$app/Contents/MacOS/ClipStack"
    cp Resources/Info.plist "$app/Contents/Info.plist"

    local icons
    icons="$(mktemp -d)"
    swift scripts/make-icon.swift "$icons/AppIcon.iconset"
    iconutil -c icns "$icons/AppIcon.iconset" -o "$app/Contents/Resources/AppIcon.icns"
    rm -rf "$icons"
}
