#!/bin/zsh
# Installs MouseSwipe into ~/Applications and starts it automatically at login.
# Extra arguments are passed to the program, e.g.: ./install.sh --button 4 --distance 400
set -euo pipefail
cd "$(dirname "$0")"

./build.sh

DEST="$HOME/Applications/MouseSwipe.app"
PLIST="$HOME/Library/LaunchAgents/local.mouseswipe.plist"
LOG=/tmp/mouseswipe.log

mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents"
launchctl bootout "gui/$(id -u)/local.mouseswipe" 2>/dev/null || true
rm -f "$LOG"
rm -rf "$DEST"
cp -R build/MouseSwipe.app "$DEST"

ARGS_XML="    <string>$DEST/Contents/MacOS/MouseSwipe</string>"
for a in "$@"; do ARGS_XML+=$'\n'"    <string>$a</string>"; done

cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>local.mouseswipe</string>
  <key>ProgramArguments</key>
  <array>
$ARGS_XML
  </array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>StandardOutPath</key><string>$LOG</string>
  <key>StandardErrorPath</key><string>$LOG</string>
</dict>
</plist>
EOF

# A new build has a new signature, so the old Accessibility entry no longer matches.
# Reset it so the system asks for the permission again.
tccutil reset Accessibility local.mouseswipe >/dev/null 2>&1 || true

launchctl bootstrap "gui/$(id -u)" "$PLIST"
echo "Installed to $DEST and started (launch at login enabled)."
echo ""
echo "➜ Now turn on the switch next to “MouseSwipe” in the Accessibility window that opens."
echo "  The program starts working on its own within a few seconds."
echo "Log: $LOG"
sleep 1
open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"

echo ""
echo "Waiting for the permission (up to 3 min)..."
for i in {1..180}; do
  if grep -q "MouseSwipe is running" "$LOG" 2>/dev/null; then
    echo "✅ MouseSwipe has the permission and is running."
    exit 0
  fi
  sleep 1
done
echo "⚠️  Still no permission. If “MouseSwipe” is not in the Accessibility list, add it with the “+” button:"
echo "   $DEST"
echo "   The program starts working on its own once the permission is granted."
