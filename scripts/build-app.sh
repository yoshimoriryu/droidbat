#!/bin/sh
# Build build/DroidBat.app: release binary + Info.plist, ad-hoc signed.
# Notification banners need a signed bundle.
set -eu
cd "$(dirname "$0")/.."

swift build -c release --product DroidBat
bin="$(swift build -c release --show-bin-path)/DroidBat"

app="build/DroidBat.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$bin" "$app/Contents/MacOS/DroidBat"
cp Resources/Info.plist "$app/Contents/Info.plist"

codesign --force --sign - --options runtime "$app"
codesign --verify --strict "$app"
echo "built $app"
