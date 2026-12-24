#!/usr/bin/env bash
set -euo pipefail

SCRIPTS_DIR="${1:-$(cd "$(dirname "$0")" && pwd)}"
OUT_BIN_DIR="${2:-./work/bin}"
MOD_CACHE="/tmp/swift_mod_cache"

mkdir -p "$OUT_BIN_DIR" "$MOD_CACHE"

echo "[1/3] Compiling analyze_media..."
swiftc -O -module-cache-path "$MOD_CACHE" \
  -framework Foundation -framework AVFoundation -framework Accelerate -framework Vision -framework CoreImage \
  "$SCRIPTS_DIR/analyze_media.swift" -o "$OUT_BIN_DIR/analyze_media"

echo "[2/3] Compiling analyze_photos..."
swiftc -O -module-cache-path "$MOD_CACHE" \
  -framework Foundation -framework Vision -framework CoreImage -framework ImageIO -framework UniformTypeIdentifiers \
  "$SCRIPTS_DIR/analyze_photos.swift" -o "$OUT_BIN_DIR/analyze_photos"

echo "[3/3] Compiling mv_renderer..."
swiftc -O -module-cache-path "$MOD_CACHE" \
  -framework Foundation -framework AVFoundation -framework CoreImage -framework CoreGraphics -framework CoreText -framework AppKit -framework Metal \
  "$SCRIPTS_DIR/mv_renderer.swift" -o "$OUT_BIN_DIR/mv_renderer"

echo "Built all 3 macOS native tools in: $OUT_BIN_DIR"
