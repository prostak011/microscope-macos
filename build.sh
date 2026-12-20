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
if [[ -n "${DEVELOPER_ID:-}" ]]; then
  : "${NOTARY_PROFILE:?Specify a notarytool keychain profile}"
  codesign --force --options runtime --timestamp --entitlements Camera.entitlements -s "$DEVELOPER_ID" "$app"
else
  codesign --force -s - "$app"
fi
codesign --verify --strict "$app"
if [[ "${1:-}" == "--local" ]]; then
  dest="$PWD/Микроскоп.app"
  [[ ! -e "$dest" ]] || { echo "Уже существует $dest"; exit 1; }
  ditto "$app" "$dest"
  codesign --verify --strict "$dest"
  exit 0
fi
ln -s /Applications "$tmp/disk/Applications"
hdiutil create -quiet -fs HFS+ -volname 'Микроскоп' -srcfolder "$tmp/disk" -format UDZO "$tmp/out.dmg"
if [[ -n "${DEVELOPER_ID:-}" ]]; then
  codesign --timestamp -s "$DEVELOPER_ID" "$tmp/out.dmg"
  xcrun notarytool submit "$tmp/out.dmg" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$tmp/out.dmg"
  xcrun stapler validate "$tmp/out.dmg"
fi
mv "$tmp/out.dmg" Microscope-1.0.0-arm64.dmg
