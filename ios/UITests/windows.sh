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

cases=("Stop none" "Stop old" "Stop fresh" "Stop all")

do_install() {
    local games name
    xcrun simctl bootstatus "$id" -b
    xcrun simctl install "$id" build/Build/Products/Debug-iphonesimulator/Containizer.app
    games=$(data)/Documents/Games
    for name in "${cases[@]}"; do
        mkdir -p "$games/$name"
        cp UITests/Windows/stopcheck.exe "$games/$name/"
        # With these two it counts as a Unity IL2CPP game.
        echo "Not a library" | tee "$games/$name/GameAssembly.dll" > "$games/$name/UnityPlayer.dll"
    done
}

do_walk() {
    local failed=0 data name copies
    rm -rf "$out"
    mkdir -p "$out"
    data=$(data)
    # The app keeps only two logs.
    while sleep 2; do
        for name in "$data"/Documents/madeira-log*.txt; do [ -f "$name" ] && cp "$name" "$out/log-$(stat -f %i "$name").txt"; done
    done & copies=$!
    TEST_RUNNER_PICTURES=$out TEST_RUNNER_GAMES=$data/Documents/Games \
        xcode test-without-building -only-testing:Tour/Program -collect-test-diagnostics never || failed=1
    sleep 3
    kill $copies
    for name in "${cases[@]}"; do cp "$data/Documents/Games/$name/stopcheck.txt" "$out/$name.txt" || true; done
    find ~/Library/Logs/DiagnosticReports -name 'Containizer*' -exec mv {} "$out/" \;
    return $failed
}

do_check() {
    local name
    for name in "${cases[@]}"; do echo "== $name"; cat "$out/$name.txt" || true; done
    grep -hoE '\[(ctx-refresh-64|suspend-safe|real-susp|getctx-x18)\].{0,120}' "$out"/log-*.txt | sort | uniq -c | head -40
    # With all the repairs next to nothing may get lost (Wine on a PC: one in thousands), and enough must have been looked at.
    awk -F'[= ]' '{ for (i = 1; i < NF; i++) v[$i] = $(i + 1); if (v["looked"] >= 500 && v["lost"] * 500 <= v["looked"]) good++ }
        END { exit good != 4 }' "$out/Stop all.txt"
}

[ $# -gt 0 ] || set -- boot build install walk check
for part; do "do_$part"; done
