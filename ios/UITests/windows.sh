#!/usr/bin/env bash
# Starts real Windows programs in the simulator, with the whole engine, and plays with them. Pictures, logs and what the
# programs have noticed go to build/windows. Needs a Mac with an Apple chip, Xcode 26 or 27, XcodeGen, mingw-w64 and what
# Engine/fetch.sh and Engine/build.sh make.
#   windows.sh boot       begins to start the simulator, which takes a while
#   windows.sh programs   the same program for both processors
#   windows.sh build      the app and the walk
#   windows.sh install    puts all of that into the simulator
#   windows.sh walk
#   windows.sh check      what the programs have noticed
# All of them without a word. PHONE is the name of another simulator.
set -euo pipefail
cd "$(dirname "$0")/.."
phone=${PHONE:-iPhone 17e} # Its screen is as large as that of an iPhone 13 Pro.
id=$(xcrun simctl list devices available --json | jq -re --arg name "$phone" '[.devices[][] | select(.name == $name)][0].udid') ||
    { echo "This Mac has no simulator called $phone" >&2; exit 1; }
xcode() { xcodebuild -project Containizer.xcodeproj -scheme Containizer -destination "id=$id" -derivedDataPath build "$@"; }
out=$PWD/build/windows

do_boot() { xcrun simctl boot "$id"; }

do_programs() {
    local machine
    mkdir -p build
    for machine in x86_64 i686; do
        $machine-w64-mingw32-gcc -municode -mwindows -O2 -s -o build/probe-$machine.exe UITests/Windows/probe.c -lgdi32
    done
}

do_build() {
    ditto Engine/out Engine/out-simulator
    python3 Engine/simulator.py Engine/out-simulator
    xcodegen generate --quiet --spec project-engine-simulator.yml
    xcode -quiet -configuration Debug build-for-testing
}

data() { xcrun simctl get_app_container "$id" app.containizer data; }

do_install() {
    local games
    xcrun simctl bootstatus "$id" -b
    xcrun simctl install "$id" build/Build/Products/Debug-iphonesimulator/Containizer.app
    games=$(data)/Documents/Games
    mkdir -p "$games/Проба" "$games/Проба 32"
    cp build/probe-x86_64.exe "$games/Проба/probe.exe"
    cp build/probe-i686.exe "$games/Проба 32/probe.exe"
    touch "$games/Проба 32/child"
}

do_walk() {
    local failed=0 data name
    rm -rf "$out"
    mkdir -p "$out"
    TEST_RUNNER_PICTURES=$out xcode test-without-building -only-testing:Tour/Program -collect-test-diagnostics never || failed=1
    data=$(data)
    cp "$data"/Documents/madeira-log*.txt "$out/" || true
    for name in "Проба" "Проба 32"; do cp "$data/Documents/Games/$name/probe.txt" "$out/$name.txt" || true; done
    find ~/Library/Logs/DiagnosticReports -name 'Containizer*' -exec mv {} "$out/" \;
    return $failed
}

# <file> <beginning of a line>...
noticed() {
    local file=$1 line
    shift
    for line; do
        grep -q "^$line" "$out/$file" || { echo "$file has no line \"$line\""; missing=1; }
    done
}

do_check() {
    missing=0
    noticed "Проба.txt" 'screen 1280 x 720' 'language 419, letters 1251' 'desktop 1280 x 720' 'in front 1, root of the scene 1' \
        'press at 6[34]. 3[56].' 'let go at 6[34]. 3[56].' 'key 32 down' 'key 32 up' \
        'letter 1040' 'letter 1085' 'letter 1103' 'letter 49' 'key 27 down' 'end after .* code 0'
    # The scene of this one lies at 183, 30.
    noticed "Проба 32.txt" 'language 419, letters 1251' 'in front 1, root of the scene 1' 'press at 4[56]. 3[23].' \
        'let go at 4[56]. 3[23].' 'key 67 down'
    return $missing
}

[ $# -gt 0 ] || set -- boot programs build install walk check
for part; do "do_$part"; done
