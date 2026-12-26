#!/usr/bin/env python3
"""Collects the licences of all libraries in libphone_key.a: they want to go with the app.

cargo metadata --format-version 1 --filter-platform aarch64-apple-ios | licenses.py > licenses.txt
"""
import json
import re
import sys
from pathlib import Path

data = json.load(sys.stdin)
used = {node["id"] for node in data["resolve"]["nodes"]} - set(data["workspace_members"])
owners, without = {}, []
for package in sorted((p for p in data["packages"] if p["id"] in used), key=lambda p: p["name"]):
    name = f"{package['name']} {package['version']} ({package['license'] or 'see below'})"
    files = [f for f in sorted(Path(package["manifest_path"]).parent.iterdir()) if f.is_file() and re.match(r"(un)?licen[cs]e|copying|notice|copyright", f.name, re.I)]
    # Most of them have the same texts.
    for file in files:
        owners.setdefault(file.read_text(errors="replace").strip(), []).append(name)
    if not files:
        without.append(f"{name}, {', '.join(package['authors']) or 'no author named'}, {package['repository'] or package['homepage'] or ''}")

print("Libraries that let the iPhone make its key and renew the app. Their sources are on https://crates.io.")
for text, names in owners.items():
    print("\n" + "=" * 100, *dict.fromkeys(names), "", text, sep="\n")
if without:
    print("\n" + "=" * 100, "These have no licence text of their own:", *without, sep="\n")
