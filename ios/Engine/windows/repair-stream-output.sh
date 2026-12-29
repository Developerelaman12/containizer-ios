#!/usr/bin/env bash
# repair-stream-output.sh <folder of the Windows files>: repairs Direct3D 11 for 64-bit games, which comes ready-made with
# the engine. It makes the change of stream-output.patch in the finished file: stream-output.s takes the place of the test
# and of two messages.
set -euo pipefail
file=$1/arm64ec-windows/d3d11.dll
is() { echo "$1  $file" | shasum -a 256 -c - > /dev/null 2>&1; }

repaired=22a0cb07d074f4822a46647a9fe4605f323f9ed25ed244ee4469ee0930fe0fe8
is "$repaired" && exit
# Another version of the engine has this function elsewhere, or does not need this at all.
is c04d4f2744ff541c2857d010535dd93e931b0106a879deac3b13c92a8802ae3b || { echo "$file is not the one of Madeira 0.3.6" >&2; exit 1; }
# MTLD3D11DeviceImpl::CreateGeometryShaderWithStreamOutput
xxd -r -p <<END | dd of="$file" bs=1 seek=21588 conv=notrunc 2> /dev/null
b90a00348802407989088b521f01096b210a00545f070031c0010054891e40b98a8200916f0a8952690900344b4540b8290500516b01148b
6c0140799f010f6b41ffff546c1540799f05007141080054e80f40b9e8010035e8031baae903192aea031f2a0b5540390861009129050071
4a090b0b81ffff5428008052e80f00b9e88300910a0100b9e80b00f91f2003d5
END
is "$repaired" || { echo "$file was not repaired" >&2; exit 1; }
