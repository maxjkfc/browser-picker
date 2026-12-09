#!/usr/bin/env bash
# Builds build/BrowserPicker.app (ad-hoc signed). `./build.sh --install` also copies it to ~/Applications.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release
APP=build/BrowserPicker.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/BrowserPicker" "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"

if [[ "${1:-}" == "--install" ]]; then
    mkdir -p ~/Applications
    rm -rf ~/Applications/BrowserPicker.app
    cp -R "$APP" ~/Applications/BrowserPicker.app
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f ~/Applications/BrowserPicker.app
    echo "installed: ~/Applications/BrowserPicker.app"
fi
