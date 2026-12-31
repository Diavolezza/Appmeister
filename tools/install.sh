#!/bin/bash
# Baut die App und installiert sie unter /Applications.
set -euo pipefail
cd "$(dirname "$0")/.."
name=Appmeister
built="build/Build/Products/Release/$name.app"
target="/Applications/$name.app"

xcodebuild -project "$name.xcodeproj" -scheme "$name" -configuration Release -derivedDataPath build -packageAuthorizationProvider netrc -quiet build
codesign --verify --strict "$built"
pkill -x "$name" || true
sleep 1
rm -rf "$target"
ditto "$built" "$target"
rm -rf "$built"   # Eine zweite Kopie würde macOS verwirren, etwa beim Anmeldeobjekt.
open "$target"
