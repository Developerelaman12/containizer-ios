#!/usr/bin/env bash
# Walks through the app in the simulator and puts a picture of every screen into build/pictures.
# Needs a Mac with Xcode 26 or 27 and XcodeGen, but not the engine.
#   run.sh build   the app and the walk
#   run.sh boot    the simulator, with the app and a few games in it
#   run.sh walk
#   run.sh film    the opening and the stars after it
# All of them without a word. PHONE is the name of another simulator.
set -euo pipefail
cd "$(dirname "$0")/.."
phone=${PHONE:-iPhone 17e} # Its screen is as large as that of an iPhone 13 Pro.
id=$(xcrun simctl list devices available --json | jq -re --arg name "$phone" '[.devices[][] | select(.name == $name)][0].udid') ||
    { echo "This Mac has no simulator called $phone" >&2; exit 1; }
xcode() { xcodebuild -project Containizer.xcodeproj -scheme Containizer -destination "id=$id" -derivedDataPath build "$@"; }

do_build() {
    xcodegen generate --quiet
    xcode -quiet build-for-testing
    swiftc -o build/samples Core/*.swift Tests/{Pe,Zip}Builder.swift UITests/Samples/main.swift
}

documents() { echo "$(xcrun simctl get_app_container "$id" app.containizer data)/Documents"; }

do_boot() {
    xcrun simctl bootstatus "$id" -b
    xcrun simctl install "$id" build/Build/Products/Debug-iphonesimulator/Containizer.app
    build/samples "$(documents)" UITests/Samples/icon.png
}

do_walk() {
    rm -rf build/pictures build/site
    mkdir build/pictures build/site
    # A small internet for the library: a list of games, the page of one and its archive.
    cp "$(documents)/Inbox/polar.zip" build/site/polar-windows.zip
    cp UITests/Site/* UITests/Samples/icon.png build/site
    cp build/site/polar-windows.zip build/site/polar-mac.zip
    python3 -m http.server 8123 --bind 127.0.0.1 --directory build/site >build/site.log 2>&1 &
    trap "kill $!" EXIT
    TEST_RUNNER_PICTURES=$PWD/build/pictures xcode test-without-building -collect-test-diagnostics never
    # What another app has passed on is a copy.
    [ ! -e "$(documents)/Inbox/polar.zip" ] || { echo "The archive stayed after its game was taken" >&2; exit 1; }
}

do_film() {
    xcrun simctl io "$id" recordVideo --codec h264 --force build/pictures/opening.mov &
    local camera=$!
    sleep 5
    SIMCTL_CHILD_NIGHT=1 xcrun simctl launch --terminate-running-process "$id" app.containizer
    sleep 25
    kill -INT $camera
    wait $camera
}

[ $# -gt 0 ] || set -- build boot walk film
for part; do "do_$part"; done
