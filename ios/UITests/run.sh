#!/usr/bin/env bash
# Walks through the app in the simulator and puts a picture of every screen into build/pictures.
# Needs a Mac with Xcode 27 and XcodeGen, but not the engine.
#   run.sh [name of the simulator]
set -euo pipefail
cd "$(dirname "$0")/.."
phone=${1:-iPhone 17e} # Its screen is as large as that of an iPhone 13 Pro.
id=$(xcrun simctl list devices available --json | jq -re --arg name "$phone" '[.devices[][] | select(.name == $name)][0].udid') ||
    { echo "This Mac has no simulator called $phone" >&2; exit 1; }
build() { xcodebuild -quiet -project Containizer.xcodeproj -scheme Containizer -destination "id=$id" -derivedDataPath build "$@"; }

xcodegen generate --quiet
build build-for-testing
xcrun simctl bootstatus "$id" -b
xcrun simctl install "$id" build/Build/Products/Debug-iphonesimulator/Containizer.app

swiftc -o build/samples Core/*.swift Tests/PeBuilder.swift UITests/Samples/main.swift
data=$(xcrun simctl get_app_container "$id" app.containizer data)
build/samples "$data/Documents/Games" UITests/Samples/icon.png

rm -rf build/pictures
mkdir build/pictures
TEST_RUNNER_PICTURES=$PWD/build/pictures build test-without-building
