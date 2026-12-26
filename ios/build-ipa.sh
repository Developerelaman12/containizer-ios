#!/usr/bin/env bash
# Puts together the app for a real iPhone: build/Containizer.ipa. Needs a Mac with Xcode 26 or 27, XcodeGen
# and the engine, see Engine/README.md. Whoever installs the app signs it with their own Apple ID.
set -euo pipefail
cd "$(dirname "$0")"
xcodegen generate --quiet --spec project-engine.yml
# Not Release: games crash in such a build of the engine.
xcodebuild -quiet -project Containizer.xcodeproj -scheme Containizer -configuration Debug \
    -destination generic/platform=iOS -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
app=build/Build/Products/Debug-iphoneos/Containizer.app
# The engine looks for its own functions by their names while it runs.
xcrun dyld_info -exports "$app/Containizer" | grep macdrv_functions > /dev/null ||
    { echo "The engine would not find its functions in this app" >&2; exit 1; }
[ -z "$(find "$app/PlugIns" -name '*.dylib')" ] || { echo "The helper must be one file, see project-engine.yml" >&2; exit 1; }

# Nobody's signature, but the program that installs the app reads from it what the app asks iOS for.
codesign --force --sign - "$app/PlugIns/MadeiraJITHelper.appex"
codesign --force --sign - --entitlements Config/Containizer.entitlements "$app"
rm -rf build/Payload build/Containizer.ipa
mkdir build/Payload
mv "$app" build/Payload/
cd build
zip -qry Containizer.ipa Payload
rm -rf Payload
