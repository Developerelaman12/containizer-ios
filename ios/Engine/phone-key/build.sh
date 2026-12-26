#!/usr/bin/env bash
# Builds libphone_key.a for iPhones into ../out. Needs rustup, but no iPhone and no other part of the engine.
# "cargo test" checks it on any computer.
set -euo pipefail
cd "$(dirname "$0")"
export IPHONEOS_DEPLOYMENT_TARGET=18.0
rustup target add aarch64-apple-ios
cargo build --release --locked --target aarch64-apple-ios
mkdir -p ../out
cp target/aarch64-apple-ios/release/libphone_key.a ../out/
cargo metadata --locked --format-version 1 --filter-platform aarch64-apple-ios | python3 licenses.py > ../out/phone-key-licenses.txt
