#!/bin/zsh
# Builds MouseSwipe.app (background app, no Dock icon).
set -euo pipefail
cd "$(dirname "$0")"

APP=build/MouseSwipe.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"

swiftc -O -o "$APP/Contents/MacOS/MouseSwipe" Sources/main.swift

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>local.mouseswipe</string>
  <key>CFBundleName</key><string>MouseSwipe</string>
  <key>CFBundleExecutable</key><string>MouseSwipe</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleVersion</key><string>1.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST

codesign --force --sign - --identifier local.mouseswipe "$APP"
echo "Built: $PWD/$APP"
