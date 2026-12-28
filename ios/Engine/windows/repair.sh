#!/usr/bin/env bash
# repair.sh <folder of the Windows files>: repairs Direct3D 11 for 64-bit games, which comes ready-made with the engine.
# It makes the change of shared-frames.patch in the finished file, where one of two calls becomes "do nothing".
set -euo pipefail
file=$1/arm64ec-windows/d3d11.dll
is() { echo "$1  $file" | shasum -a 256 -c - > /dev/null 2>&1; }

repaired=6dd274bb905893e4e380653b4482f9b1e515888efbab6812a344ded4e3bd5554
is "$repaired" && exit
# Another version of the engine has these calls elsewhere, or does not need this at all.
is c04d4f2744ff541c2857d010535dd93e931b0106a879deac3b13c92a8802ae3b || { echo "$file is not the one of Madeira 0.3.6" >&2; exit 1; }
# DeviceTexture::OpenOn for 2D pictures: the second AddRef, with a lock and without one.
for place in 349020 349140; do printf '\x1f\x20\x03\xd5' | dd of="$file" bs=1 seek=$place conv=notrunc 2> /dev/null; done
is "$repaired" || { echo "$file was not repaired" >&2; exit 1; }
