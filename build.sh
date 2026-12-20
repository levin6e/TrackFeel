#!/bin/sh
# Builds TrackFeel.app. Optional: SIGN="Your Identity" ./build.sh  (default: ad-hoc)
set -e
cd "$(dirname "$0")"
APP=build/TrackFeel.app
rm -rf "$APP" && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -target arm64-apple-macos14 Sources/TrackFeel/*.swift -o "$APP/Contents/MacOS/TrackFeel"
cp Resources/Info.plist "$APP/Contents/"
cp Resources/AppIcon.icns Resources/loudness.json "$APP/Contents/Resources/"
codesign --force -s "${SIGN:--}" "$APP"
echo "Built $APP"
