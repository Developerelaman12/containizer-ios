#!/usr/bin/env bash
# Brings the engine, which is the two files that Madeira 0.3.6 was released as. README.md tells what is in them.
#   fetch.sh source    what the iOS libraries are built from -> source
#   fetch.sh runtime   the Windows files, ready to use       -> runtime
# Needs curl and unzip. The two files stay in downloads.
set -euo pipefail
cd "$(dirname "$0")"
release=https://github.com/willfaust/Madeira/releases/download/v0.3.6
repository=https://raw.githubusercontent.com/willfaust/Madeira/f19336c12d44a7b64ec0af8f75cab0bdab47aa26

get() { # <address> <sha256> <file>
    if [ ! -f "$3" ]; then
        curl -fsSL --retry 3 -o "$3.part" "$1"
        mv "$3.part" "$3"
    fi
    echo "$2  $3" | shasum -a 256 -c -
}

fetch_source() {
    local file=downloads/Madeira-0.3.6-source.zip top="Madeira 0.3.6 source/Madeira"
    get "$release/${file##*/}" b7d8a2994c3ec6046ef4a606c1dfa9a7ebbd838f1b01e91876038a96ca250b79 "$file"
    unzip -q "$file" "$top/*" -x "$top/FEX/*" -d part
    # These three suit only the computer the release was made on. The repository has them for every computer.
    local sum path
    while read -r sum path; do
        rm -f "part/$top/$path"
        get "$repository/$path" "$sum" "part/$top/$path"
    done <<'END'
1ecdbc2d839b45548fb393783e8bb2c6dec5b47eb90ebed84b88c2bbfbb7e96b tools/build/build-wine.sh
941b155dbbf03c0e9af95950202f3334e4399e15076894900f04c1cbe782bbb5 build/gnutls-ios/build.sh
073f903be98e973ff38f4d79f2c48d61ef938754a77b1caedda79c9f05a068c2 app/Madeira/d3d12/libmetalirconverter.dylib
END
    local repair
    for repair in *.patch; do patch -s -d "part/$top" -p1 < "$repair"; done
    mv "part/$top" source
}

fetch_runtime() {
    local file=downloads/Madeira-0.3.6.ipa top=Payload/Madeira.app name wanted
    get "$release/${file##*/}" 3e086fa239eae50a995959fbfabc762adc77a18142a05e3238857fe928cf64f6 "$file"
    # Not in one line with "local": the bash of macOS would keep only the last name.
    wanted=("$top/"{cacert.pem,game-config-folders.txt,madeira-jit.js,prefix-template.tar.gz})
    for name in {aarch64,arm64ec,i386}-windows x86_64-{opengl,vcruntime} gl d3d12 vulkan openal compat nls \
        fonts-{arial,ja} soundfont legal licenses; do wanted+=("$top/$name/*"); done
    # Without what Containizer never turns on: a shop, OpenCL and second copies of two graphics libraries.
    unzip -q "$file" "${wanted[@]}" -x "$top/arm64ec-windows/dock*" "$top/gl/"lib{MetalCL,vulkan_kosmickrisp}'*' \
        "$top/d3d12/libmetalirconverter-4.0.3.dylib" -d part
    mv "part/$top" runtime
}

mkdir -p downloads
[ $# -gt 0 ] || set -- source runtime
for name; do
    [ ! -d "$name" ] || { echo "$name is here already"; continue; }
    rm -rf part
    "fetch_$name"
    rm -rf part
    echo "got $name"
done
