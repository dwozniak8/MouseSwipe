#!/bin/zsh
# Stops MouseSwipe and removes the app and its login item.
set -u
launchctl bootout "gui/$(id -u)/local.mouseswipe" 2>/dev/null
rm -f "$HOME/Library/LaunchAgents/local.mouseswipe.plist"
rm -rf "$HOME/Applications/MouseSwipe.app"
tccutil reset Accessibility local.mouseswipe >/dev/null 2>&1
echo "MouseSwipe uninstalled. (Settings kept in ~/.config/mouseswipe — delete manually if you like.)"
