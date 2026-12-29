#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scratch="${ARENA_BUILD_DIR:-${TMPDIR:-/tmp}/ArenaPickBuild-$UID}"
stage="$(mktemp -d "${TMPDIR:-/tmp}/ArenaPickSource.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
cp -R Package.swift Sources "$stage/"
swift build --package-path "$stage" --scratch-path "$scratch" --disable-index-store -j 2 --product ArenaPickSelector
app="${ARENA_APP_PATH:-$HOME/Applications/Arena Pick Selector Live.app}"
mkdir -p "$app/Contents/MacOS"
install -m 755 "$scratch/debug/ArenaPickSelector" "$app/Contents/MacOS/ArenaPickSelector"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Arena Pick Selector Live</string>
<key>CFBundleDisplayName</key><string>Arena Pick Selector Live</string>
<key>CFBundleIdentifier</key><string>org.openarena.ArenaPickSelector.Live</string>
<key>CFBundleExecutable</key><string>ArenaPickSelector</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
mkdir -p "$app/Contents/Resources"
install -m 644 Assets/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$app"
