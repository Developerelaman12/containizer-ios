#!/usr/bin/env bash
# Checks everything that does not need an iPhone. Works on Linux and macOS with a Swift compiler.
# Folders of real games may be given to see what the app thinks of them.
set -euo pipefail
cd "$(dirname "$0")/.."
out=$(mktemp -d)
trap 'rm -rf "${out:?}"' EXIT
swiftc -j4 -swift-version 5 -o "$out/tests" Core/*.swift Tests/*.swift
"$out/tests" "$@"
