"""Lets the simulator use what was built for a real iPhone. On a Mac with an Apple chip both run the same code, only the
name of the platform in the files differs.
   simulator.py <file or folder>...   changes libraries and programs in place"""
import struct
import sys
from pathlib import Path

IPHONE, SIMULATOR = 2, 7
LC_BUILD_VERSION = 0x32
MACHO = b"\xcf\xfa\xed\xfe"


def convert(data, at):
    """One program or library that begins at this place."""
    changed = 0
    count = struct.unpack_from("<I", data, at + 16)[0]
    at += 32
    for _ in range(count):
        command, size = struct.unpack_from("<2I", data, at)
        if command == LC_BUILD_VERSION and struct.unpack_from("<I", data, at + 8)[0] == IPHONE:
            struct.pack_into("<I", data, at + 8, SIMULATOR)
            changed += 1
        at += size
    return changed


def members(data):
    """The places of the files in a static library."""
    at = 8
    while at + 60 <= len(data):
        name, size = data[at:at + 16], int(data[at + 48:at + 58])
        start = at + 60
        # A long name stands before the file itself.
        yield start + (int(name[3:]) if name.startswith(b"#1/") else 0)
        at = start + size + size % 2


for name in sys.argv[1:]:
    root = Path(name)
    for file in [root] if root.is_file() else sorted(p for p in root.rglob("*") if p.is_file() and not p.is_symlink()):
        with file.open("rb") as start:
            head = start.read(8)
        if head[:4] != MACHO and head != b"!<arch>\n":
            continue
        data = bytearray(file.read_bytes())
        places = [0] if head[:4] == MACHO else [at for at in members(data) if data[at:at + 4] == MACHO]
        changed = sum(convert(data, at) for at in places)
        if changed:
            file.write_bytes(data)
        print(f"{file.name}: {changed} of {len(places)}")
