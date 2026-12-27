"""pack.py <tree>: makes the unpacked packages independent of Termux and checks that nothing is missing.

The packages were built for /data/data/com.termux, a folder of another app that Android hides from ours.
"""
import os
import re
import struct
import subprocess
import sys

APP = b"/data/data/app.containizer/files"
LIB = b"/data/data/com.termux/files/usr/lib"
SOCKETS = b"/data/data/com.termux/files/usr/tmp/"
SOCKET_USERS = {"wineserver", "ntdll.so"}
DRIVE_Y = b"\0/data/data/com.termux/files/\0"
# Without a window system Wine knows only these sizes of the screen, none of them wide. The first two stay for old games.
MODES = {(32, 1024, 768): (32, 1280, 720), (16, 640, 480): (32, 960, 540), (16, 800, 600): (32, 1600, 900), (16, 1024, 768): (32, 1920, 1080)}
# Part of every Android.
SYSTEM = {"libc.so", "libdl.so", "libm.so", "liblog.so", "libandroid.so", "libaaudio.so"}
# Loaded by name while running. Without fontconfig Wine calls an empty address and starts explorer.exe endlessly.
BY_NAME = ["libfontconfig.so", "libfreetype.so", "libgnutls.so", "libvulkan.so.1", "libvulkan_freedreno.so"]
# Wine works without them: sound and windows have drivers of their own, see sound/ and screen/windows.c.
UNUSED = {"winepulse.so", "winewayland.so", "winex11.so"}

root = sys.argv[1]
libs = os.path.join(root, "lib")
patched = {"library path": 0, "sockets": 0, "drive y": 0, "screen sizes": 0}


def mode(bits, width, height):
    """A piece of DEVMODEW: bits per pixel, width, height, flags, refresh rate."""
    return struct.pack("<5I", bits, width, height, 0, 60)


def replace(data, old, new, what):
    """Keeps the length, so nothing else in the file moves."""
    count = data.count(old)
    assert len(old) == len(new), what
    patched[what] += count
    return data.replace(old, new)


with_sockets = set()
missing = [f"no {name}" for name in BY_NAME if not os.path.exists(os.path.join(libs, name))]
for folder, _, names in os.walk(root):
    for name in names:
        path = os.path.join(folder, name)
        if os.path.islink(path):
            continue
        with open(path, "rb") as f:
            if f.read(4) != b"\x7fELF":
                continue
            f.seek(0)
            data = f.read()
        way = os.path.relpath(libs, folder)
        origin = b"$ORIGIN" if way == "." else b"$ORIGIN/" + way.encode()
        new = replace(data, b"\0" + LIB + b"\0", b"\0" + origin.ljust(len(LIB), b"\0") + b"\0", "library path")
        if SOCKETS in new:
            with_sockets.add(name)
        new = replace(new, SOCKETS, APP.ljust(len(SOCKETS), b"/"), "sockets")
        new = replace(new, DRIVE_Y, b"\0" + b"/sdcard".ljust(len(DRIVE_Y) - 1, b"\0"), "drive y")
        if name == "win32u.so":
            for old, wide in MODES.items():
                new = replace(new, mode(*old), mode(*wide), "screen sizes")
        if new != data:
            with open(path, "wb") as f:
                f.write(new)
        dynamic = subprocess.run(["readelf", "-d", path], capture_output=True, text=True, check=True).stdout
        for need in re.findall(r"\(NEEDED\).*\[(.*)\]", dynamic):
            here = [libs, folder]
            if name not in UNUSED and need not in SYSTEM and not any(os.path.exists(os.path.join(d, need)) for d in here):
                missing.append(f"{path} needs {need}")

print(patched)
# Wine and its server must agree on the folder where they meet.
assert SOCKET_USERS <= with_sockets, with_sockets
assert patched["screen sizes"] == len(MODES)
assert patched["library path"] > 20
sys.exit("\n".join(missing) or None)
