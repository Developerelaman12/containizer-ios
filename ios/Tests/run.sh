#!/usr/bin/env bash
# Checks everything that does not need an iPhone. Works on Linux and macOS with a Swift compiler.
# Folders and archives of real games may be given to see what the app thinks of them.
set -euo pipefail
cd "$(dirname "$0")/.."
# Every Russian text has its English one beside it (Core/Language.swift). Zip.swift holds an alphabet, not a text.
if perl -Mutf8 -CSD -ne 'print "$ARGV: $_" if /"[^"]*[А-Яа-яЁё]/ && !/tr\(|^\s*\/\// && $ARGV !~ /(Zip|Language)\.swift$/' \
    App/*.swift Core/*.swift Engine/*.swift | grep .; then
    echo "These texts have no English" >&2; exit 1
fi
# Xcode does not take two files with the same name, even from different folders.
if ls App/*.swift Core/*.swift Engine/*.swift | xargs -n1 basename | sort | uniq -d | grep .; then
    echo "These names are there twice" >&2; exit 1
fi
out=$(mktemp -d)
trap 'rm -rf "${out:?}"' EXIT
[ "$(uname)" = Darwin ] || zlib="-I Tests/linux"
swiftc -j4 -swift-version 5 ${zlib:-} -o "$out/tests" Core/*.swift Tests/*.swift
"$out/tests" "$@"
