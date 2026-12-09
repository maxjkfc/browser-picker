#!/usr/bin/env bash
# Builds build/BrowserPicker.app. `./build.sh --install` also copies it to ~/Applications.
#
# Signing: uses the local self-signed identity "BrowserPicker Local" (see create-signing-cert.sh)
# so macOS privacy grants (Full Disk Access) survive rebuilds. Without it the app is ad-hoc
# signed, and every rebuild counts as a new app that must be granted access again.
set -euo pipefail
cd "$(dirname "$0")"

IDENTITY="${SIGN_IDENTITY:-BrowserPicker Local}"

swift build -c release
APP=build/BrowserPicker.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/BrowserPicker" "$APP/Contents/MacOS/"
mkdir -p "$APP/Contents/Resources"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
cp Resources/Info.plist "$APP/Contents/Info.plist"

if security find-certificate -c "$IDENTITY" >/dev/null 2>&1; then
    codesign --force --sign "$IDENTITY" "$APP"
else
    echo "warning: identity '$IDENTITY' not found, signing ad-hoc (run ./create-signing-cert.sh)" >&2
    codesign --force --sign - "$APP"
fi

if [[ "${1:-}" == "--install" ]]; then
    LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
    mkdir -p ~/Applications
    rm -rf ~/Applications/BrowserPicker.app
    cp -R "$APP" ~/Applications/BrowserPicker.app
    "$LSREGISTER" -f ~/Applications/BrowserPicker.app
    echo "installed: ~/Applications/BrowserPicker.app"
fi
