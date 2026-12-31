#!/bin/sh
# Draws the app's screens to PNG files with made-up readings. Opens no window and leaves
# the settings of the real app alone (it has its own, removed afterwards).
#   Scripts/render.sh [folder] [language]      default: build/screens en
set -eu
cd "$(dirname "$0")/.."
OUT=${1:-build/screens}
WORK=$(mktemp -d)
ID="local.smcfan.render.$$"
trap 'rm -rf "$WORK"; defaults delete "$ID" >/dev/null 2>&1 || true; rm -f "$HOME/Library/Preferences/$ID.plist"' EXIT
APP="$WORK/Render.app/Contents"
mkdir -p "$OUT" "$APP/MacOS" "$APP/Resources"

clang -O1 -mmacosx-version-min=15.0 -ICore -c Core/smc.c -o "$WORK/smc.o"
clang -O1 -mmacosx-version-min=15.0 -ICore -c Core/stress.c -o "$WORK/stress.o"
swiftc -Onone -DRENDER -parse-as-library -swift-version 5 -target arm64-apple-macos15 \
    -Xcc -ICore -import-objc-header Resources/Bridging.h App/*.swift Scripts/render.swift "$WORK/smc.o" "$WORK/stress.o" \
    -framework IOKit -framework Metal -o "$APP/MacOS/Render"
cp -R Resources/*.lproj "$APP/Resources/"
# Its own identifier, so it never touches the settings of the real app. One per run, because two runs
# at the same time would otherwise switch each other's tab.
plutil -create xml1 "$APP/Info.plist"
plutil -insert CFBundleIdentifier -string "$ID" "$APP/Info.plist"
plutil -insert CFBundleShortVersionString -string "$(cat VERSION)" "$APP/Info.plist"
plutil -insert CFBundleExecutable -string Render "$APP/Info.plist"
plutil -insert CFBundleDevelopmentRegion -string en "$APP/Info.plist"
"$APP/MacOS/Render" "$OUT" -AppleLanguages "(${2:-en})"
