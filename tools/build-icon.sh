#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p Assets
swift tools/make-icon.swift Assets/AppIcon.png
temporary="$(mktemp -d "${TMPDIR:-/tmp}/ArenaPickIcon.XXXXXX")"
trap 'rmdir "$temporary/AppIcon.iconset" 2>/dev/null || true; rmdir "$temporary" 2>/dev/null || true' EXIT
mkdir "$temporary/AppIcon.iconset"
for size in 16 32 64 128 256 512; do
    sips -z "$size" "$size" Assets/AppIcon.png --out "$temporary/AppIcon.iconset/icon_${size}x${size}.png" >/dev/null
    double=$((size * 2))
    sips -z "$double" "$double" Assets/AppIcon.png --out "$temporary/AppIcon.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$temporary/AppIcon.iconset" -o Assets/AppIcon.icns
