#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="AGY Limit Bar"
BUNDLE_DIR="/Applications/${APP_NAME}.app"
BIN_NAME="AGYLimitBar"
PLIST_AGENT="$HOME/Library/LaunchAgents/com.agylimitbar.app.plist"

echo "[1/4] Building native macOS Cocoa binary..."
mkdir -p "$DIR/build"
clang \
  -fobjc-arc \
  -O2 \
  -Wall \
  -framework Cocoa \
  "$DIR/Sources/main.m" \
  -o "$DIR/build/$BIN_NAME"

echo "[2/4] Packaging app bundle: $BUNDLE_DIR"
pkill -x "$BIN_NAME" 2>/dev/null || true
sleep 0.4
rm -rf "$BUNDLE_DIR"
mkdir -p "$BUNDLE_DIR/Contents/MacOS" "$BUNDLE_DIR/Contents/Resources"
cp "$DIR/build/$BIN_NAME" "$BUNDLE_DIR/Contents/MacOS/$BIN_NAME"
chmod 755 "$BUNDLE_DIR/Contents/MacOS/$BIN_NAME"

cat > "$BUNDLE_DIR/Contents/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>AGYLimitBar</string>
    <key>CFBundleIdentifier</key>
    <string>com.agylimitbar.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>AGY Limit Bar</string>
    <key>CFBundleDisplayName</key>
    <string>AGY Limit Bar</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>12.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

# Ad-hoc sign for local execution
codesign --force --deep --sign - "$BUNDLE_DIR" 2>/dev/null || true

echo "[3/4] Installing LaunchAgent (auto-start at login)..."
mkdir -p "$HOME/Library/LaunchAgents"
cat > "$PLIST_AGENT" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.agylimitbar.app</string>
    <key>ProgramArguments</key>
    <array>
        <string>${BUNDLE_DIR}/Contents/MacOS/${BIN_NAME}</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <false/>
</dict>
</plist>
EOF

echo "[4/4] Launching $APP_NAME..."
open "$BUNDLE_DIR"
sleep 1
pgrep -fl "$BIN_NAME" || true
echo "[DONE] AGY Limit Bar is running in your macOS menu bar."
