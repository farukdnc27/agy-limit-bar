#!/usr/bin/env bash
set -euo pipefail

pkill -x "AGYLimitBar" 2>/dev/null || true
rm -rf "/Applications/AGY Limit Bar.app"
rm -f "$HOME/Library/LaunchAgents/com.agylimitbar.app.plist"
defaults delete com.agylimitbar.app 2>/dev/null || true
echo "AGY Limit Bar has been uninstalled."
