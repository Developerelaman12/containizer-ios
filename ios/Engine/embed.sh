#!/bin/bash
# A step of the Xcode build: puts the ready parts of the engine into the app.
set -euo pipefail
cd "$SRCROOT/Engine"
app=$TARGET_BUILD_DIR/$CONTENTS_FOLDER_PATH
sign() { codesign --force --timestamp=none --sign "${EXPANDED_CODE_SIGN_IDENTITY:--}" "$@"; }

ditto runtime "$app"
# Switched off: with the shared frames freed, a game with many films closed within minutes in five versions (0.8 to
# 0.12), every time at the end of a film. Without it the same game played 13 minutes and 130 films, and about 8 MB
# stay behind for every film. It comes back when the end of a film is safe.
# windows/repair.sh "$app"
# The shader compiler stood still for ever on a shader of a Godot game.
windows/repair-shaders.sh "$app"
# Models with bones and particles of Godot games stood still or were not there.
windows/repair-stream-output.sh "$app"
# Files of Microsoft, which the notices of the engine leave out too. Wine has its own ones, all but MFC.
rm -f "$app"/x86_64-vcruntime/*.dll "$app/x86_64-opengl/dxil.dll"
ditto source/app/Madeira/fonts-core "$app/fonts-core"
ditto out/phone-key-licenses.txt "$app/licenses/phone-key.txt"
sign "$app"/{gl,d3d12}/*.dylib

# The helper finds this framework in the app: tools that sign the app again do not look inside of the helper.
framework=$app/Frameworks/StikJIT.framework
rm -rf "$framework"
ditto source/app/Frameworks/StikJIT.xcframework/ios-arm64/StikJIT.framework "$framework"
# iOS does not install a framework without this file.
cat > "$framework/Info.plist" <<END
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleExecutable</key><string>StikJIT</string>
	<key>CFBundleIdentifier</key><string>$PRODUCT_BUNDLE_IDENTIFIER.StikJIT</string>
	<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
	<key>CFBundleName</key><string>StikJIT</string>
	<key>CFBundlePackageType</key><string>FMWK</string>
	<key>CFBundleShortVersionString</key><string>1.0</string>
	<key>CFBundleSupportedPlatforms</key><array><string>iPhoneOS</string></array>
	<key>CFBundleVersion</key><string>1</string>
	<key>MinimumOSVersion</key><string>26.0</string>
</dict>
</plist>
END
sign "$framework"
