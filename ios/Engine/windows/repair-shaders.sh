#!/usr/bin/env bash
# repair-shaders.sh <folder of the Windows files>: repairs the shader compiler for 64-bit games, which comes ready-made
# with the engine. It makes the change of shader-conditionals.patch in the finished file: two jumps get another aim.
set -euo pipefail
file=$1/arm64ec-windows/wined3d.dll
is() { echo "$1  $file" | shasum -a 256 -c - > /dev/null 2>&1; }

repaired=ec48522f5f95ea93b9fc1aed8ffad5dd667c4236c23d5e6da25264cfd6b210e4
is "$repaired" && exit
# Another version of the engine has this function elsewhere, or does not need this at all.
is dff9289abd7b1067f3a2246ddf72e3f96cd2e7d14c8ccde278a0b1bcbc41f14b || { echo "$file is not the one of Madeira 0.3.31" >&2; exit 1; }
# evaluate_conditionals_recurse: "not a choice" and "a choice by another condition" both go to "nothing to change".
printf '\x81\x07\x00\x54' | dd of="$file" bs=1 seek=1824072 conv=notrunc 2> /dev/null
printf '\x00\x07\x00\x36' | dd of="$file" bs=1 seek=1824088 conv=notrunc 2> /dev/null
is "$repaired" || { echo "$file was not repaired" >&2; exit 1; }
