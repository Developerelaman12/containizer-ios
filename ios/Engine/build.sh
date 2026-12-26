#!/usr/bin/env bash
# Builds the iOS libraries of the engine from source, after fetch.sh. Needs a Mac with Xcode 26 or 27, and Homebrew.
#   build.sh wine       Wine: its core, its server, its windows, and what they need
#   build.sh llvm       the compiler that is a part of DXMT, takes the longest
#   build.sh graphics   DXMT, which draws Direct3D with Metal, after llvm
# The result is in out. Wine and the other two do not need each other.
set -euo pipefail
cd "$(dirname "$0")"
libraries=source/app/Madeira
# The engine patches Wine and DXMT with "git apply", which skips files that belong to another repository, here ours.
export GIT_CEILING_DIRECTORIES="$PWD/source"

run() { # <script of the engine>...
    local script
    for script; do echo "=== $script"; bash "source/$script.sh"; done
}

build_wine() {
    brew install bison llvm
    # Local: these compilers are not for the other parts.
    local PATH="$(brew --prefix bison)/bin:$(brew --prefix llvm)/bin:$PATH"
    run tools/build/{setup-llvm-mingw,build-wine} build/{freetype,gnutls}-ios/build tools/build/sync-gnutls-libs \
        build/{ffmpeg,wineserver,ntdll-unix,win32u-unix}/build
    cp $libraries/lib{wineserver,ntdll_unix,win32u_unix,gnutls,hogweed,nettle,gmp,avformat,avcodec,swresample,avutil}.a out/
}

build_llvm() { run tools/build/build-llvm-ios; }

build_graphics() {
    brew install gnu-sed
    # The engine asks sed which of its patches are in DXMT already. The sed of macOS does not find any.
    local PATH="$(brew --prefix gnu-sed)/libexec/gnubin:$PATH"
    xcodebuild -downloadComponent MetalToolchain
    run tools/build/{build-shader-headers,build-dxmt-ios}
    cp $libraries/libdxmt_combined.a out/
}

mkdir -p out
[ $# -gt 0 ] || set -- wine llvm graphics
for part; do "build_$part"; done
