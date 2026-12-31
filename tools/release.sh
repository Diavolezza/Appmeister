#!/bin/bash
# Baut ein Archiv, lässt es von Apple beglaubigen und packt es als ZIP für ein GitHub-Release.
# Angemeldet wird mit dem Konto, das in Xcode unter Settings > Accounts eingerichtet ist.
set -euo pipefail
cd "$(dirname "$0")/.."
name=Appmeister
out=build/release
rm -rf "$out"; mkdir -p "$out"

xcodebuild -project "$name.xcodeproj" -scheme "$name" -configuration Release \
  -destination "generic/platform=macOS" -derivedDataPath build/archive -archivePath "$out/$name.xcarchive" -packageAuthorizationProvider netrc -quiet archive

cat > "$out/export.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>developer-id</string>
  <key>destination</key><string>upload</string>
  <key>teamID</key><string>H2TPCP2Q8W</string>
  <key>signingStyle</key><string>manual</string>
  <key>signingCertificate</key><string>Developer ID Application</string>
</dict></plist>
P
xcodebuild -exportArchive -archivePath "$out/$name.xcarchive" -exportOptionsPlist "$out/export.plist" \
  -exportPath "$out/upload" -allowProvisioningUpdates

echo "Hochgeladen. Warten auf Apple."
for _ in $(seq 60); do
  if xcodebuild -exportNotarizedApp -archivePath "$out/$name.xcarchive" -exportPath "$out/app" > "$out/notar.log" 2>&1; then break; fi
  sleep 20
done
app="$out/app/$name.app"
[ -d "$app" ] || { cat "$out/notar.log"; exit 1; }
xcrun stapler validate "$app"
spctl -a -vv "$app"
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
ditto -c -k --keepParent "$app" "$out/$name-$version.zip"
lipo -archs "$app/Contents/MacOS/$name"
shasum -a 256 "$out/$name-$version.zip"
