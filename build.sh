#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
app="$tmp/disk/Микроскоп.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp -X Info.plist "$app/Contents/"
cp -X Scope.icns "$app/Contents/Resources/"
clang -O3 -arch arm64 -framework CoreImage -framework CoreVideo -framework CoreMedia -mmacosx-version-min=14 -fobjc-arc -framework Cocoa -framework AVFoundation -framework QuartzCore scope.m -o "$app/Contents/MacOS/Scope"
codesign --force -s - "$app"
codesign --verify --strict "$app"
ln -s /Applications "$tmp/disk/Applications"
hdiutil create -quiet -fs HFS+ -volname 'Микроскоп' -srcfolder "$tmp/disk" -format UDZO "$tmp/out.dmg"
mv "$tmp/out.dmg" Microscope-1.0.0-arm64.dmg
