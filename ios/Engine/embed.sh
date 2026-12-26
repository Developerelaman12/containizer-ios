#!/bin/bash
# A step of the Xcode build: puts the ready parts of the engine into the app.
set -euo pipefail
cd "$SRCROOT/Engine"
app=$TARGET_BUILD_DIR/$CONTENTS_FOLDER_PATH
sign() { codesign --force --timestamp=none --sign "${EXPANDED_CODE_SIGN_IDENTITY:--}" "$@"; }

ditto runtime "$app"
ditto source/app/Madeira/fonts-core "$app/fonts-core"
ditto out/phone-key-licenses.txt "$app/licenses/phone-key.txt"
if [ "$PLATFORM_NAME" = iphonesimulator ]; then python3 simulator.py "$app"/{gl,d3d12}; fi
sign "$app"/{gl,d3d12}/*.dylib
# The rest is for the helper, which only an iPhone needs.
if [ "$PLATFORM_NAME" = iphonesimulator ]; then exit; fi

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
