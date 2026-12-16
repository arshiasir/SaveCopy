#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

git clone --depth 1 --filter=blob:none --sparse https://github.com/dkaraush/tinyasr.git "$TMP_DIR/tinyasr"
cd "$TMP_DIR/tinyasr"
git sparse-checkout set src include

cargo build --release --features c-api

cp target/release/libtinyasr.a "$SCRIPT_DIR/libtinyasr.a"
cp include/tinyasr.h "$SCRIPT_DIR/tinyasr.h"
cp LICENSE "$SCRIPT_DIR/LICENSE.tinyasr"

echo "Built $SCRIPT_DIR/libtinyasr.a ($(du -h "$SCRIPT_DIR/libtinyasr.a" | awk '{print $1}'))"
